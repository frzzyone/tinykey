## Cách build Tinykey cho macOS

Yêu cầu: macOS Ventura (13) trở lên, Xcode 15 trở lên.

**Bằng Xcode:** mở `Sources/OpenKey/macOS/OpenKey.xcodeproj`, chọn team của bạn trong *Signing & Capabilities*, rồi vào *Product → Archive → Distribute App → Custom → Copy App* để lấy `Tinykey.app`.

**Bằng dòng lệnh:**
```sh
xcodebuild -project Sources/OpenKey/macOS/OpenKey.xcodeproj -scheme OpenKey -configuration Release \
  -derivedDataPath build DEVELOPMENT_TEAM=<team ID của bạn> build
open build/Build/Products/Release
```
Không có certificate của Apple? Thay `DEVELOPMENT_TEAM=…` bằng `CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM=` để build bản ký ad-hoc (macOS sẽ hỏi lại quyền Accessibility sau mỗi lần build).

Chép `Tinykey.app` vào `/Applications` rồi cấp quyền ở *System Settings → Privacy & Security → Accessibility*. Mỗi lần build lại, nên ký bằng cùng một certificate để macOS giữ quyền Accessibility.

Kiểm tra nhanh (phím chuyển, bảng gõ tắt, bộ gõ):
```sh
cd Sources/OpenKey/macOS
swiftc ModernKey/SwitchKey.swift SwitchKeyCheck/main.swift -o /tmp/skc && /tmp/skc
cd ..
clang++ -std=c++17 -fsanitize=address -Iengine engine/*.cpp macOS/EngineCheck/main.cpp -o /tmp/ec && /tmp/ec
```

**Tinykey 3 (thử nghiệm):** bộ gõ dùng InputMethodKit, target `Tinykey3`, mã nguồn ở `Sources/OpenKey/macOS/InputMethod`. `InputMethod/install.sh` kiểm tra phần gõ rồi build; `InputMethod/install.sh install` còn chép vào `~/Library/Input Methods` và đăng ký với macOS. Sau đó chọn kiểu gõ có biểu tượng V trong menu bàn phím. Cài đặt và bảng gõ tắt vẫn đọc từ Tinykey 2.x. `scripts/release.sh Tinykey3` ký và notarize `Tinykey3.zip` nhưng không tải lên GitHub: đăng bằng tay với tag `v3.…` và không bao giờ đánh dấu *Latest*, vì Tinykey 2 và Homebrew lấy bản *Latest*.

Phát hành: tăng `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`, rồi chạy `scripts/release.sh` (ký bằng chứng chỉ Developer ID có trong keychain, notarize bằng khóa App Store Connect; không cần đăng nhập Xcode, chạy được cả khi máy đang khóa; tạo bản phát hành **nháp** kèm `Tinykey.zip`). Tải về kiểm tra, rồi bấm *Publish release*: `update-tap.yml` sẽ cập nhật cask trong `frzzyone/homebrew-tap`.
