# Tám ngôi sao bí mật

Tám ngôi sao, mỗi sao giấu một cái tên. Nhiều người mở cùng lúc, sao nào có người chọn thì biến mất trên mọi máy. Mỗi người nhận tên mình trước, bốc một sao, và không bao giờ trúng tên chính mình.

## Cài đặt

1. Tạo project trên [Supabase](https://supabase.com/dashboard), mở **SQL Editor**, dán toàn bộ `supabase.sql` rồi bấm **Run**. Ghi lại mã xáo lại hiện ở kết quả.
2. Vào **Settings > API Keys** lấy publishable key (`sb_publishable_...`), và lấy Project URL. Điền hai giá trị vào đầu phần script trong `index.html`.
3. Trên GitHub: **Settings > Pages > Deploy from a branch > main / (root)**. Hoặc import repo vào Vercel, không cần cấu hình build.

## Bảo mật

- Publishable key để công khai được. Không bao giờ đưa secret key lên repo.
- Tên nằm trong schema `rieng`, API không đọc được. Tên chỉ trả về cho máy đã mở sao.
- Quên mã xáo lại: chạy `select ma from rieng.cau_hinh;` trong SQL Editor.

## Đổi tên

Sửa danh sách trong hàm `rieng.xao()` ở `supabase.sql`, chạy lại file, rồi bấm "Xáo lại từ đầu" trên trang.
