# Tinykey
### [Tải bản mới nhất](https://github.com/frzzyone/tinykey/releases/latest)
[![GitHub release](https://img.shields.io/github/v/release/frzzyone/tinykey.svg)](https://github.com/frzzyone/tinykey/releases/latest)

**Tinykey** là bộ gõ tiếng Việt nhỏ gọn, miễn phí và nguồn mở cho máy Mac, dành cho người gõ tiếng Việt hằng ngày và người đang dùng OpenKey trên macOS mới.

- **Không gạch chân** chữ đang gõ, khác với bộ gõ mặc định của macOS: Tinykey sửa chữ bằng kỹ thuật `Backspace`.
- **Telex, VNI, Simple Telex 1 và 2**, gõ đúng cả trên layout Dvorak, Colemak…
- **Nhớ chế độ Anh/Việt cho từng ứng dụng**; chuyển bằng phím tùy chọn, kể cả chỉ phím 🌐 (Globe).
- **Gõ tắt** tự viết hoa theo cách gõ (ko → không, Ko → Không, KO → KHÔNG).
- **Tự nhập cấu hình và bảng gõ tắt từ OpenKey** ở lần chạy đầu.

**Yêu cầu:** macOS 13 Ventura trở lên, kể cả macOS 27; máy Apple silicon hoặc Intel; quyền Accessibility.

Tinykey tiếp nối [OpenKey](https://github.com/tuyenvm/OpenKey) của Mai Vũ Tuyên (chưa có bản phát hành mới từ 2022): giữ bộ máy gõ quen thuộc, bỏ các phần đã lỗi thời và sửa các lỗi trên macOS mới. Giấy phép [GPL-3.0](LICENSE).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/input-dark.png">
    <img src="docs/images/input-light.png" width="360" alt="Tab Bộ gõ: chế độ gõ, kiểu gõ, phím chuyển và các tuỳ chọn chính tả">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/macros-dark.png">
    <img src="docs/images/macros-light.png" width="360" alt="Tab Gõ tắt: bảng gõ tắt và các tuỳ chọn gõ nhanh">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-dark.png">
    <img src="docs/images/menu-light.png" width="150" alt="Menu trên thanh menu: chọn kiểu gõ, mở bảng điều khiển, gõ tắt">
  </picture>
</p>

## Cài đặt
**Homebrew:**
```
brew install --cask frzzyone/tap/tinykey
```
Cập nhật: `brew upgrade --cask tinykey`

**Thủ công:** tải `Tinykey.zip` từ [trang phát hành](https://github.com/frzzyone/tinykey/releases/latest), giải nén rồi kéo `Tinykey.app` vào thư mục `Applications`.

Bản phát hành được ký Developer ID và notarize qua Apple.

Tinykey cần quyền Accessibility để nhận và sửa phím bạn gõ: *System Settings → Privacy & Security → Accessibility*, bật `Tinykey`. Tinykey chỉ dùng mạng để hỏi GitHub xem có bản mới không.

Khi dùng Tinykey, hãy tắt các bộ gõ tiếng Việt khác để tránh xung đột.

**Đang dùng OpenKey?** Lần chạy đầu, Tinykey tự nhập cấu hình và bảng gõ tắt từ OpenKey, rồi đề nghị thoát OpenKey. Hãy gỡ `OpenKey.app` (cả trong *System Settings → General → Login Items*): chạy hai bộ gõ cùng lúc sẽ gây lỗi.

## Tính năng
Các mục có dấu \* tắt sẵn, bật trong *Bảng điều khiển*.

- **Kiểu gõ:** Telex, VNI, Simple Telex 1, Simple Telex 2. Bảng mã Unicode.
- **Bấm biểu tượng trên thanh menu** để chuyển Anh/Việt, chuột phải (hoặc ⌃-bấm) để mở menu.
- **Phím chuyển Anh/Việt tùy chọn** (mặc định ⌥Z), kể cả chỉ bấm phím 🌐 (Globe) — Tinykey chặn tác vụ 🌐 của macOS khi dùng nó để chuyển.
- **Kiểm tra chính tả**, tự khôi phục phím với từ sai\*, tạm tắt chính tả bằng phím ⌃\*.
- **Đặt dấu kiểu mới**\* (oà, uý thay vì òa, úy).
- **Gõ tắt** với nội dung dài, nhập và xuất file kiểu UniKey.
- **Gõ nhanh**\*: cc=ch, gg=gi, kk=kh, nn=ng, qq=qu, pp=ph, tt=th; phụ âm đầu f→ph, j→gi, w→qu (khi gõ VNI hoặc Simple Telex 1); phụ âm cuối g→ng, h→nh, k→ch.
- **Chuyển chế độ thông minh:** nhớ chế độ Anh/Việt cho từng ứng dụng.
- **Viết hoa chữ cái đầu câu**\*, tạm tắt bộ gõ bằng phím ⌘\*, tự tắt tiếng Việt khi bộ gõ hệ thống không phải tiếng Anh.
- **Tự động tương thích:** sửa lỗi gợi ý trên thanh địa chỉ trình duyệt, Excel, Spotlight; gõ đúng trên layout Dvorak, Colemak…
- Khởi động cùng macOS. Mỗi lần mở, Tinykey kiểm tra bản mới và mở trang tải về nếu bạn đồng ý; việc cài đặt do bạn tự làm.

So với OpenKey, Tinykey bỏ: bảng mã cũ (TCVN3, VNI Windows, Unicode tổ hợp, CP1258) và công cụ chuyển mã, biểu tượng trên Dock, biểu tượng màu, tiếng beep, bản Windows/Linux, cùng các tuỳ chọn ít dùng (z w j f làm phụ âm, gõ tắt ở chế độ tiếng Anh, sửa lỗi Chromium). Nếu một ứng dụng gõ bị lỗi, thử `defaults write io.github.frzzyone.tinykey SendKeyStepByStep 1` rồi mở lại Tinykey. Xem [CHANGELOG](CHANGELOG.md).

## Tự build
Xem [macOS_Build.md](macOS_Build.md).

## Tác giả & giấy phép
- **Tinykey:** [frzzyone](https://github.com/frzzyone). Báo lỗi, góp ý: [GitHub Issues](https://github.com/frzzyone/tinykey/issues).
- **OpenKey (bản gốc):** Mai Vũ Tuyên — [tuyenvm/OpenKey](https://github.com/tuyenvm/OpenKey). Ủng hộ tác giả OpenKey: [tuyenvm.github.io/donate](https://tuyenvm.github.io/donate.html).

Tinykey phát hành theo giấy phép [GPL-3.0](LICENSE), như OpenKey.
