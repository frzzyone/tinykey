## Cách build OpenKey Next cho macOS

Yêu cầu: macOS Ventura (13) trở lên, Xcode 15 trở lên.

**Bằng Xcode:** mở `Sources/OpenKey/macOS/OpenKey.xcodeproj`, chọn team của bạn trong *Signing & Capabilities*, rồi vào *Product → Archive → Distribute App → Custom → Copy App* để lấy `OpenKey Next.app`.

**Bằng dòng lệnh:**
```sh
xcodebuild -project Sources/OpenKey/macOS/OpenKey.xcodeproj -scheme OpenKey -configuration Release \
  -derivedDataPath build DEVELOPMENT_TEAM=<team ID của bạn> build
open build/Build/Products/Release
```

Chép `OpenKey Next.app` vào `/Applications` rồi cấp quyền ở *System Settings → Privacy & Security → Accessibility*. Mỗi lần build lại, nên ký bằng cùng một certificate để macOS giữ quyền Accessibility.

Kiểm tra nhanh phần mã hoá phím tắt:
```sh
cd Sources/OpenKey/macOS
swiftc ModernKey/SwitchKey.swift SwitchKeyCheck/main.swift -o /tmp/skc && /tmp/skc
```

Bản phát hành chính thức được build, ký Developer ID và notarize tự động bởi `.github/workflows/macos-release.yml` khi đẩy tag `vX.Y.Z`.
