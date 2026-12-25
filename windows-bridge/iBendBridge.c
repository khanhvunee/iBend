/*
 * iBendBridge.c - Ultra-low-latency Plug & Play USB MIDI Bridge for Windows
 * Connects directly to Apple Mobile Device Service (usbmuxd on 127.0.0.1:27015)
 * -> tunnels over Lightning/USB-C to iBend.app (port 24850)
 * -> outputs MIDI directly into a virtual MIDI port "iBend USB MIDI" via teVirtualMIDI.dll
 */

#define _CRT_SECURE_NO_WARNINGS
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <mmsystem.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _MSC_VER
#pragma comment(lib, "ws2_32.lib")
#pragma comment(lib, "winmm.lib")
#endif

#define USBMUXD_HOST "127.0.0.1"
#define USBMUXD_PORT 27015
#define IBEND_DEVICE_PORT 24850
#define TE_VM_FLAGS_PARSE_RX 1

typedef void *LPVM_MIDI_PORT;
typedef void (CALLBACK *LPVM_MIDI_DATA_CB)(LPVM_MIDI_PORT midiPort, LPBYTE midiDataBytes, DWORD length, DWORD_PTR dwCallbackInstance);
typedef LPVM_MIDI_PORT (CALLBACK *fn_virtualMIDICreatePortEx2)(LPCWSTR portName, LPVM_MIDI_DATA_CB callback, DWORD_PTR dwCallbackInstance, DWORD maxSysexLength, DWORD flags);
typedef BOOL (CALLBACK *fn_virtualMIDISendData)(LPVM_MIDI_PORT midiPort, LPBYTE midiDataBytes, DWORD length);
typedef void (CALLBACK *fn_virtualMIDIShutdown)(LPVM_MIDI_PORT midiPort);
typedef void (CALLBACK *fn_virtualMIDIClosePort)(LPVM_MIDI_PORT midiPort);

#pragma pack(push, 1)
typedef struct {
    uint32_t length;
    uint32_t version;
    uint32_t message;
    uint32_t tag;
} usbmuxd_header_t;
#pragma pack(pop)

static volatile BOOL g_running = TRUE;
static LPVM_MIDI_PORT g_midiPort = NULL;
static HMIDIOUT g_winmmOut = NULL;
static fn_virtualMIDISendData pVirtualMIDISendData = NULL;
static fn_virtualMIDIShutdown pVirtualMIDIShutdown = NULL;
static fn_virtualMIDIClosePort pVirtualMIDIClosePort = NULL;

static void send_midi_3bytes(uint8_t b0, uint8_t b1, uint8_t b2) {
    if (g_midiPort && pVirtualMIDISendData) {
        uint8_t msg[3] = { b0, b1, b2 };
        pVirtualMIDISendData(g_midiPort, msg, 3);
    } else if (g_winmmOut) {
        DWORD packed = (DWORD)b0 | ((DWORD)b1 << 8) | ((DWORD)b2 << 16);
        midiOutShortMsg(g_winmmOut, packed);
    }
}

static void send_midi_2bytes(uint8_t b0, uint8_t b1) {
    if (g_midiPort && pVirtualMIDISendData) {
        uint8_t msg[2] = { b0, b1 };
        pVirtualMIDISendData(g_midiPort, msg, 2);
    } else if (g_winmmOut) {
        DWORD packed = (DWORD)b0 | ((DWORD)b1 << 8);
        midiOutShortMsg(g_winmmOut, packed);
    }
}

static BOOL try_open_winmm_fallback(int forcedIndex) {
    UINT n = midiOutGetNumDevs();
    for (UINT i = 0; i < n; i++) {
        MIDIOUTCAPSA caps;
        if (midiOutGetDevCapsA(i, &caps, sizeof(caps)) != MMSYSERR_NOERROR) continue;
        BOOL match = (forcedIndex >= 0) ? ((int)i == forcedIndex) :
            (strstr(caps.szPname, "iBend") != NULL ||
             strstr(caps.szPname, "loopMIDI") != NULL ||
             strstr(caps.szPname, "LoopBe") != NULL ||
             strstr(caps.szPname, "Virtual") != NULL);
        if (match) {
            if (midiOutOpen(&g_winmmOut, i, 0, 0, CALLBACK_NULL) == MMSYSERR_NOERROR) {
                printf("[OK] Using WinMM MIDI OUT [%u]: \"%s\"\n", i, caps.szPname);
                return TRUE;
            }
        }
    }
    return FALSE;
}

static BOOL WINAPI ConsoleCtrlHandler(DWORD ctrlType) {
    (void)ctrlType;
    g_running = FALSE;
    return TRUE;
}

static int recv_exact(SOCKET s, void *buf, int len) {
    uint8_t *p = (uint8_t *)buf;
    int got = 0;
    while (got < len && g_running) {
        int r = recv(s, (char *)(p + got), len - got, 0);
        if (r <= 0) return -1;
        got += r;
    }
    return (got == len) ? 0 : -1;
}

static int send_exact(SOCKET s, const void *buf, int len) {
    const uint8_t *p = (const uint8_t *)buf;
    int sent = 0;
    while (sent < len && g_running) {
        int r = send(s, (const char *)(p + sent), len - sent, 0);
        if (r <= 0) return -1;
        sent += r;
    }
    return (sent == len) ? 0 : -1;
}

static SOCKET connect_usbmuxd_socket(void) {
    SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s == INVALID_SOCKET) return INVALID_SOCKET;

    int yes = 1;
    setsockopt(s, IPPROTO_TCP, TCP_NODELAY, (const char *)&yes, sizeof(yes));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = inet_addr(USBMUXD_HOST);
    addr.sin_port = htons(USBMUXD_PORT);

    if (connect(s, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        closesocket(s);
        return INVALID_SOCKET;
    }
    return s;
}

static int usbmuxd_send_plist(SOCKET s, uint32_t tag, const char *xml) {
    uint32_t xmlLen = (uint32_t)strlen(xml);
    usbmuxd_header_t hdr;
    hdr.length = (uint32_t)sizeof(hdr) + xmlLen;
    hdr.version = 1;
    hdr.message = 8; // Plist message
    hdr.tag = tag;

    if (send_exact(s, &hdr, sizeof(hdr)) != 0) return -1;
    if (send_exact(s, xml, (int)xmlLen) != 0) return -1;
    return 0;
}

static char *usbmuxd_recv_plist(SOCKET s, uint32_t *outLen) {
    usbmuxd_header_t hdr;
    if (recv_exact(s, &hdr, sizeof(hdr)) != 0) return NULL;
    if (hdr.length < sizeof(hdr) || hdr.length > 1024 * 1024) return NULL;

    uint32_t bodyLen = hdr.length - (uint32_t)sizeof(hdr);
    char *buf = (char *)malloc(bodyLen + 1);
    if (!buf) return NULL;

    if (bodyLen > 0 && recv_exact(s, buf, (int)bodyLen) != 0) {
        free(buf);
        return NULL;
    }
    buf[bodyLen] = '\0';
    if (outLen) *outLen = bodyLen;
    return buf;
}

// Finds first USB-connected iPhone DeviceID in ListDevices XML response
static int parse_first_usb_device_id(const char *xml) {
    const char *cursor = xml;
    while ((cursor = strstr(cursor, "<key>DeviceID</key>")) != NULL) {
        const char *intStart = strstr(cursor, "<integer>");
        if (!intStart) break;
        intStart += 9;
        int devId = atoi(intStart);

        // Verify this dict block has ConnectionType USB (within next ~400 chars before next DeviceID)
        const char *nextDev = strstr(intStart, "<key>DeviceID</key>");
        const char *connUSB = strstr(intStart, "<string>USB</string>");
        if (connUSB && (!nextDev || connUSB < nextDev) && devId > 0) {
            return devId;
        }
        cursor = intStart;
    }
    return -1;
}

static int parse_result_number(const char *xml) {
    const char *numKey = strstr(xml, "<key>Number</key>");
    if (!numKey) return -1;
    const char *intStart = strstr(numKey, "<integer>");
    if (!intStart) return -1;
    return atoi(intStart + 9);
}

static int query_first_usb_device_id(void) {
    SOCKET s = connect_usbmuxd_socket();
    if (s == INVALID_SOCKET) return -2; // usbmuxd not running

    const char *listXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
        "<plist version=\"1.0\">\n"
        "<dict>\n"
        "  <key>MessageType</key><string>ListDevices</string>\n"
        "  <key>ClientVersionString</key><string>iBendBridge</string>\n"
        "  <key>ProgName</key><string>iBendBridge</string>\n"
        "</dict>\n"
        "</plist>\n";

    if (usbmuxd_send_plist(s, 1, listXml) != 0) {
        closesocket(s);
        return -1;
    }

    char *resp = usbmuxd_recv_plist(s, NULL);
    closesocket(s);
    if (!resp) return -1;

    int devId = parse_first_usb_device_id(resp);
    free(resp);
    return devId;
}

static SOCKET connect_to_iphone_ibend(int deviceId) {
    SOCKET s = connect_usbmuxd_socket();
    if (s == INVALID_SOCKET) return INVALID_SOCKET;

    char connectXml[512];
    unsigned int netPort = (unsigned int)htons(IBEND_DEVICE_PORT);
    snprintf(connectXml, sizeof(connectXml),
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
        "<plist version=\"1.0\">\n"
        "<dict>\n"
        "  <key>MessageType</key><string>Connect</string>\n"
        "  <key>ClientVersionString</key><string>iBendBridge</string>\n"
        "  <key>ProgName</key><string>iBendBridge</string>\n"
        "  <key>DeviceID</key><integer>%d</integer>\n"
        "  <key>PortNumber</key><integer>%u</integer>\n"
        "</dict>\n"
        "</plist>\n",
        deviceId, netPort);

    if (usbmuxd_send_plist(s, 2, connectXml) != 0) {
        closesocket(s);
        return INVALID_SOCKET;
    }

    char *resp = usbmuxd_recv_plist(s, NULL);
    if (!resp) {
        closesocket(s);
        return INVALID_SOCKET;
    }

    int errNum = parse_result_number(resp);
    free(resp);
    if (errNum != 0) {
        closesocket(s);
        return INVALID_SOCKET;
    }

    // Tunnel is now raw TCP directly to iBend.app:24850 on the iPhone!
    return s;
}

int main(int argc, char *argv[]) {
    int forcedWinmmPort = -1;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--port") == 0 && i + 1 < argc) {
            forcedWinmmPort = atoi(argv[++i]);
        }
    }

    setvbuf(stdout, NULL, _IONBF, 0);
    SetConsoleTitleA("iBend USB MIDI Bridge (Plug & Play)");
    SetConsoleCtrlHandler(ConsoleCtrlHandler, TRUE);
    timeBeginPeriod(1);
    SetPriorityClass(GetCurrentProcess(), HIGH_PRIORITY_CLASS);
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);

    printf("==================================================\n");
    printf("  iBend USB MIDI Bridge - Low-Latency Windows Host\n");
    printf("==================================================\n");

    HMODULE hVM = NULL;
    if (forcedWinmmPort < 0) {
        hVM = LoadLibraryA("teVirtualMIDI.dll");
        if (hVM) {
            fn_virtualMIDICreatePortEx2 pCreatePort = (fn_virtualMIDICreatePortEx2)GetProcAddress(hVM, "virtualMIDICreatePortEx2");
            pVirtualMIDISendData = (fn_virtualMIDISendData)GetProcAddress(hVM, "virtualMIDISendData");
            pVirtualMIDIShutdown = (fn_virtualMIDIShutdown)GetProcAddress(hVM, "virtualMIDIShutdown");
            pVirtualMIDIClosePort = (fn_virtualMIDIClosePort)GetProcAddress(hVM, "virtualMIDIClosePort");
            if (pCreatePort && pVirtualMIDISendData && pVirtualMIDIClosePort) {
                g_midiPort = pCreatePort(L"iBend USB MIDI", NULL, 0, 65535, TE_VM_FLAGS_PARSE_RX);
            }
        }
    }

    if (g_midiPort) {
        printf("[OK] Virtual MIDI Port created: \"iBend USB MIDI\"\n");
        printf("     -> Select \"iBend USB MIDI\" as MIDI Input in FL Studio / DAW.\n\n");
    } else if (try_open_winmm_fallback(forcedWinmmPort)) {
        printf("     -> Bridge ready.\n\n");
    } else {
        DWORD vmErr = GetLastError();
        printf("[ERROR] Cannot create virtual MIDI port 'iBend USB MIDI' (teVirtualMIDI err=%lu).\n", vmErr);
        printf("  Fix: Install loopMIDI (by Tobias Erichsen) so teVirtualMIDI kernel driver is active,\n");
        printf("       OR pass --port <N> to target an existing WinMM MIDI OUT port.\n");
        if (hVM) FreeLibrary(hVM);
        timeEndPeriod(1);
        return 1;
    }

    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) {
        printf("[ERROR] WSAStartup failed.\n");
        if (pVirtualMIDIShutdown) pVirtualMIDIShutdown(g_midiPort);
        pVirtualMIDIClosePort(g_midiPort);
        FreeLibrary(hVM);
        timeEndPeriod(1);
        return 1;
    }

    int lastState = 0; // 1 = no usbmuxd, 2 = no iphone, 3 = waiting app, 4 = connected
    while (g_running) {
        int devId = query_first_usb_device_id();
        if (devId == -2) {
            if (lastState != 1) {
                printf("[WAIT] Apple Mobile Device Service (usbmuxd) not reachable on 127.0.0.1:27015...\n");
                lastState = 1;
            }
            Sleep(500);
            continue;
        }
        if (devId <= 0) {
            if (lastState != 2) {
                printf("[WAIT] Plug in iPhone via USB cable...\n");
                lastState = 2;
            }
            Sleep(350);
            continue;
        }

        SOCKET tunnel = connect_to_iphone_ibend(devId);
        if (tunnel == INVALID_SOCKET) {
            if (lastState != 3) {
                printf("[WAIT] iPhone USB detected (DeviceID=%d). Open iBend app on iPhone...\n", devId);
                lastState = 3;
            }
            Sleep(300);
            continue;
        }

        printf("[CONNECTED] USB Tunnel live! DeviceID=%d <-> \"iBend USB MIDI\" (low-latency mode)\n", devId);
        lastState = 4;

        // Center pitch bend on initial connect (Channel 1: E0 00 40)
        send_midi_3bytes(0xE0, 0x00, 0x40);

        uint8_t pkt[4];
        while (g_running) {
            if (recv_exact(tunnel, pkt, 4) != 0) {
                break;
            }
            // pkt[0] = CIN (0x0E = Pitch Bend, 0x0B = CC, 0x09 = NoteOn, 0x08 = NoteOff, 0x00 = Keepalive)
            uint8_t cin = pkt[0] & 0x0F;
            if (cin == 0x00) {
                continue; // keepalive ping
            }
            if (cin == 0x0E || cin == 0x0B || cin == 0x09 || cin == 0x08 || cin == 0x0A) {
                send_midi_3bytes(pkt[1], pkt[2], pkt[3]);
            } else if (cin == 0x0C || cin == 0x0D) {
                send_midi_2bytes(pkt[1], pkt[2]);
            }
        }

        // Reset pitch bend to center on disconnect so DAW notes never stay detuned!
        send_midi_3bytes(0xE0, 0x00, 0x40);
        closesocket(tunnel);
        printf("[DISCONNECTED] iPhone tunnel closed (Pitch Bend reset to 8192). Waiting to reconnect...\n");
        lastState = 0;
        Sleep(200);
    }

    printf("\nShutting down iBendBridge...\n");
    WSACleanup();
    if (g_midiPort) {
        if (pVirtualMIDIShutdown) pVirtualMIDIShutdown(g_midiPort);
        pVirtualMIDIClosePort(g_midiPort);
    }
    if (g_winmmOut) {
        midiOutClose(g_winmmOut);
    }
    if (hVM) FreeLibrary(hVM);
    timeEndPeriod(1);
    return 0;
}
