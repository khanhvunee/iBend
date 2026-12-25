# iBend — USB 2-Way MIDI Pitch Bend cho iPhone Jailbreak (iOS 15–16 Rootless)

Biến iPhone jailbreak (palera1n / Dopamine Rootless) thành **cần Pitch Bend 2 chiều độ trễ thấp (<2ms)** cho laptop Windows 10/11 (FL Studio, Ableton, Cubase...) qua **cổng USB Lightning / USB-C**.

---

## Tính năng chính
- **Mở app là hiện Cần Bend liền luôn**: Không splash, không menu rườm rà — giao diện tối toàn màn hình tập trung hoàn toàn vào cần Pitch Bend 2 chiều (`+100%` / `0` / `-100%`).
- **14-bit High-Resolution MIDI Pitch Bend (`0..16383`, center `8192`)**: Vuốt mượt 120Hz, tự đàn hồi về giữa (`SPRING: ON`) khi thả tay hoặc chuyển sang giữ vị trí (`HOLD: ON`), kèm rung Haptic khi đi qua điểm `0` và chạm biên `±100%`.
- **Cơ chế truyền USB**:
  1. **USB Tunnel (`usbmuxd` port `24850`) + `iBendBridge.exe`** *(Khuyên dùng — Plug & Play ổn định, độ trễ <2ms)*: Cắm cáp USB là `iBendBridge.exe` tự nhận iPhone qua `Apple Mobile Device Service` (`127.0.0.1:27015`), tự tạo cổng MIDI ảo `"iBend USB MIDI"` và tự trả Pitch Bend về `8192` nếu rút cáp.
  2. **Thử nghiệm USB MIDI Gadget thuần (`IOUSBDeviceController` + `ibend-usb-probe`)**: Tích hợp sẵn công cụ probe & thử kích hoạt `IOUSBDeviceController` (`USB MIDI 1.0`) trực tiếp trong app (nút `USB GADGET`) hoặc qua SSH (`ibend-usb-probe`) để kiểm tra khả năng của kernel iOS 15–16 trên máy bạn.
  3. **CoreMIDI Virtual Source (`iBend Pitch Bend`)**: Tự động phát CoreMIDI (tương thích luôn với macOS IDAM hoặc app synth nội bộ trên iPhone).

---

## Cấu trúc Project
- `src/`: Mã nguồn iOS (`MIDIEngine`, `USBMuxTransport`, `CoreMIDITransport`, `USBGadgetTransport`, `PitchBendWheelView`, `PitchBendViewController`).
- `tools/ibend_usb_probe.m`: CLI tool (`/var/jb/usr/bin/ibend-usb-probe`) test trực tiếp `IOUSBDeviceController` từ SSH.
- `windows-bridge/`: Mã nguồn `iBendBridge.c` và file chạy sẵn `iBendBridge.exe`.
- `scripts/`: Script cài Theos (`setup_theos_wsl.sh`) và build `.deb` rootless (`build_deb.sh`) trên WSL Ubuntu.

---

## Hướng dẫn cài đặt & sử dụng

### Bước 1: Build & Cài `.deb` lên iPhone (iOS 15–16 Rootless)
Mở WSL Ubuntu trong thư mục project (`/mnt/c/Users/Khanh Vu/Desktop/iBend`):
```bash
chmod +x scripts/setup_theos_wsl.sh scripts/build_deb.sh
./scripts/setup_theos_wsl.sh
./scripts/build_deb.sh
```
Sau khi build xong, cài file `.deb` trong thư mục `packages/` qua **Sileo / Zebra / Filza** hoặc `dpkg -i` qua SSH (sau đó chạy `uicache -a` nếu icon chưa hiện).

### Bước 2: Chạy trên Windows 10/11 (Plug & Play)
1. Đảm bảo đã cài **iTunes / Apple Devices** (để có `Apple Mobile Device Service`) và **loopMIDI** (để `teVirtualMIDI.sys` tạo được cổng MIDI ảo `"iBend USB MIDI"`).
   > *Ghi chú*: Nếu chưa bật `loopMIDI` driver, bạn cũng có thể trỏ vào cổng MIDI OUT có sẵn bằng `iBendBridge.exe --port <số>`.
2. Chạy **`windows-bridge\iBendBridge.exe`**.
3. Cắm iPhone vào laptop qua cáp USB và mở app **iBend** trên iPhone:
   - Đèn trên iPhone chuyển xanh **`USB READY`**.
   - Trong **FL Studio** (`Options -> MIDI Settings`), bật Input **`iBend USB MIDI`**.
   - Gạt cần bend lên/xuống trực tiếp trên iPhone!

### Bước 3 (Tuỳ chọn): Test USB Gadget thuần (`IOUSBDeviceController`)
- Bấm nút **`USB GADGET`** ở góc trên phải app **iBend**, hoặc SSH vào iPhone chạy:
  ```bash
  sudo /var/jb/usr/bin/ibend-usb-probe
  ```
- Lưu ý: Trên iOS 15–16, `IOUSBDeviceFamily` thường giới hạn quyền `IOUSBDeviceControllerCreate` (`0xe00002c1`) và `usbmuxd` giữ quyền cấu hình USB mặc định, vì vậy chế độ `USB READY` qua `iBendBridge.exe` là phương án ổn định nhất để chơi live trên Windows.
