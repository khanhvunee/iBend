#import "USBMuxTransport.h"
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/ip.h>
#include <netinet/tcp.h>
#include <os/lock.h>
#include <pthread.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

@interface USBMuxTransport () {
    int _listenFd;
    int _clientFd;
    os_unfair_lock _fdLock;
    pthread_t _acceptThread;
    BOOL _running;
}
@property (nonatomic, assign, readwrite) BOOL isClientConnected;
@end

@implementation USBMuxTransport

- (instancetype)initWithPort:(uint16_t)port {
    self = [super init];
    if (self) {
        _port = port;
        _listenFd = -1;
        _clientFd = -1;
        _fdLock = OS_UNFAIR_LOCK_INIT;
        _running = NO;
    }
    return self;
}

- (void)dealloc {
    [self stop];
}

static void *acceptLoopEntry(void *ctx) {
    USBMuxTransport *transport = (__bridge USBMuxTransport *)ctx;
    [transport acceptLoop];
    return NULL;
}

- (void)start {
    if (_running) return;

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return;

    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    addr.sin_port = htons(_port);

    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(fd);
        return;
    }

    if (listen(fd, 4) < 0) {
        close(fd);
        return;
    }

    _listenFd = fd;
    _running = YES;
    pthread_create(&_acceptThread, NULL, acceptLoopEntry, (__bridge void *)self);
}

- (void)stop {
    if (!_running) return;
    _running = NO;

    os_unfair_lock_lock(&_fdLock);
    int cfd = _clientFd;
    _clientFd = -1;
    os_unfair_lock_unlock(&_fdLock);
    if (cfd >= 0) {
        shutdown(cfd, SHUT_RDWR);
        close(cfd);
    }

    int lfd = _listenFd;
    _listenFd = -1;
    if (lfd >= 0) {
        shutdown(lfd, SHUT_RDWR);
        close(lfd);
    }

    if (_acceptThread) {
        pthread_join(_acceptThread, NULL);
        _acceptThread = 0;
    }
    self.isClientConnected = NO;
}

- (void)configureClientSocket:(int)cfd {
    int yes = 1;
    setsockopt(cfd, IPPROTO_TCP, TCP_NODELAY, &yes, sizeof(yes));
    setsockopt(cfd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    setsockopt(cfd, SOL_SOCKET, SO_KEEPALIVE, &yes, sizeof(yes));

    int tos = IPTOS_LOWDELAY;
    setsockopt(cfd, IPPROTO_IP, IP_TOS, &tos, sizeof(tos));

    int flags = fcntl(cfd, F_GETFL, 0);
    if (flags >= 0) {
        fcntl(cfd, F_SETFL, flags | O_NONBLOCK);
    }
}

- (void)acceptLoop {
    while (_running && _listenFd >= 0) {
        struct sockaddr_in clientAddr;
        socklen_t len = sizeof(clientAddr);
        int cfd = accept(_listenFd, (struct sockaddr *)&clientAddr, &len);
        if (cfd < 0) {
            if (!_running) break;
            usleep(50000);
            continue;
        }

        [self configureClientSocket:cfd];

        os_unfair_lock_lock(&_fdLock);
        int oldFd = _clientFd;
        _clientFd = cfd;
        os_unfair_lock_unlock(&_fdLock);

        if (oldFd >= 0) {
            close(oldFd);
        }

        self.isClientConnected = YES;
        [self.delegate usbMuxTransport:self didChangeClientConnected:YES];

        // Monitor socket until client disconnects (poll every 500ms, send keepalive every 2s)
        int idleTicks = 0;
        uint8_t rxBuf[64];
        while (_running) {
            os_unfair_lock_lock(&_fdLock);
            int curFd = _clientFd;
            os_unfair_lock_unlock(&_fdLock);

            if (curFd != cfd) break;

            ssize_t n = recv(cfd, rxBuf, sizeof(rxBuf), 0);
            if (n == 0) {
                // Clean EOF
                break;
            } else if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK) {
                break;
            }

            idleTicks++;
            if (idleTicks >= 4) {
                idleTicks = 0;
                const uint8_t ping[4] = { 0x00, 0x00, 0x00, 0x00 };
                [self sendPacket4:ping];
            }
            usleep(500000);
        }

        os_unfair_lock_lock(&_fdLock);
        if (_clientFd == cfd) {
            _clientFd = -1;
            self.isClientConnected = NO;
            os_unfair_lock_unlock(&_fdLock);
            close(cfd);
            [self.delegate usbMuxTransport:self didChangeClientConnected:NO];
        } else {
            os_unfair_lock_unlock(&_fdLock);
            close(cfd);
        }
    }
}

- (void)sendPacket4:(const uint8_t[4])packet {
    os_unfair_lock_lock(&_fdLock);
    int cfd = _clientFd;
    if (cfd >= 0) {
        ssize_t sent = send(cfd, packet, 4, 0);
        if (sent < 0 && errno != EAGAIN && errno != EWOULDBLOCK) {
            _clientFd = -1;
            self.isClientConnected = NO;
            close(cfd);
            os_unfair_lock_unlock(&_fdLock);
            [self.delegate usbMuxTransport:self didChangeClientConnected:NO];
            return;
        }
    }
    os_unfair_lock_unlock(&_fdLock);
}

@end
