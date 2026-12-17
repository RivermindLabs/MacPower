# Mac Power · Theo dõi công suất sạc và nhiệt độ MacBook trên thanh menu

[English](README.md) · [Cách đo và kiểm thử](docs/measurements.md) · [Giấy phép MIT](LICENSE)

**Mac Power** cho biết bộ sạc đang cấp bao nhiêu watt, MacBook dùng bao nhiêu và bao nhiêu đi vào pin. Thanh menu macOS cập nhật mỗi 2 giây. Nhấn vào số đo để xem thêm nhiệt độ CPU, tốc độ quạt và áp lực bộ nhớ.

Ứng dụng có giao diện tiếng Việt, viết bằng SwiftUI và AppKit cho MacBook dùng Apple Silicon. Bản 1.6 đã được thử trên MacBook Pro M2 Pro vào tháng 12/2026. Danh sách cảm biến nhiệt độ hiện dành cho dòng M2. Máy dùng chip khác có thể thiếu một số chỉ số.

<p align="center">
  <img src="docs/images/power.png" width="32%" alt="Sơ đồ sạc MacBook với nguồn vào 62,1 W, máy dùng 21,5 W và pin nhận 38,5 W">
  <img src="docs/images/thermal.png" width="32%" alt="Nhiệt độ CPU, GPU, pin và SSD, tốc độ hai quạt cùng biểu đồ nhiệt độ">
  <img src="docs/images/ram.png" width="32%" alt="Biểu đồ RAM của ứng dụng, hệ thống, bộ nhớ nén và áp lực bộ nhớ">
</p>

*Ba tab Điện, Nhiệt và RAM trong Mac Power 1.7 với số liệu minh họa.*

## Làm sao biết MacBook đang sạc bao nhiêu watt?

Nhấn vào thanh menu và chọn **Điện**. Xem **Nguồn vào** để biết công suất MacBook nhận từ bộ sạc. Xem **Nạp pin** để biết phần công suất đi vào pin.

| Chỉ số | Ý nghĩa | Ví dụ |
| --- | --- | ---: |
| Bộ sạc | Công suất tối đa máy và bộ sạc đã thỏa thuận | 65 W |
| Nguồn vào | Công suất điện một chiều MacBook đang nhận | 62,1 W |
| Máy dùng | Công suất hệ thống đang tiêu thụ | 21,5 W |
| Nạp pin | Công suất đang đi vào pin | 38,5 W |

Mũi tên càng dày thì công suất càng lớn. Trên **biểu đồ miền xếp chồng**, nét đứt là nguồn vào. Vùng xanh dương là công suất máy dùng. Độ dày vùng xanh ngọc phía trên là công suất nạp pin. Khi nguồn vào ổn định, nếu vùng xanh dương dày lên và vùng xanh ngọc mỏng đi thì máy đang dùng nhiều điện hơn và pin nhận ít điện hơn.

Vùng cam dưới 0 W là công suất xả pin. Rê chuột để so sánh từng số đo tại cùng thời điểm. Biểu đồ để trống khoảng thời gian chưa có dữ liệu. Các cảm biến cập nhật độc lập nên tổng có thể chênh nhẹ.

## Cài đặt từ mã nguồn

Bạn cần MacBook Apple Silicon, macOS 14 trở lên, Swift 6 và macOS SDK. Repo đã kèm [macmon cho arm64](Vendor/macmon/README.md). Sau khi tải repo, bạn có thể biên dịch ngoại tuyến.

```sh
git clone https://github.com/nguyentran4896/MacPower.git
cd MacPower
swift test
./build.sh
open "./Mac Power.app"
```

Ứng dụng nằm trong thư mục dự án. Tìm biểu tượng trên thanh menu. Khi cập nhật, chọn **Thoát** trước khi mở bản mới. Để đọc một mẫu trong Terminal, chạy `"./Mac Power.app/Contents/MacOS/MacPower" --snapshot`.

## Đọc thanh menu

- **Tia sét** hiển thị công suất đầu vào khi cắm sạc.
- **Máy tính** hiển thị công suất máy đang dùng.
- **Nhiệt kế** hiển thị nhiệt độ CPU trung bình hoặc cao nhất.

## Đọc nhanh ba tab

- **Điện** hiển thị dòng điện (A), điện áp (V), công suất (W) cùng ước tính cho CPU, GPU, RAM, Neural Engine và đèn nền màn hình tích hợp.
- **Nhiệt** hiển thị nhiệt độ CPU trung bình, cảm biến nóng nhất, nhóm nhân hiệu năng cao và tiết kiệm điện, GPU, pin, SSD cùng tốc độ quạt khi có dữ liệu.
- **RAM** cho biết dung lượng ứng dụng và hệ thống sử dụng, bộ nhớ nén, swap và áp lực bộ nhớ.

Chọn khung 1 phút, 5 phút, 15 phút hoặc 1 giờ rồi rê chuột trên biểu đồ để xem từng thời điểm. Trong menu bánh răng, bạn có thể chọn nhiệt độ CPU trung bình hoặc cao nhất, ẩn nhiệt độ và thu gọn số đo lúc cắm sạc.

## Câu hỏi thường gặp

### Vì sao MacBook đang cắm sạc mà vẫn xả pin?

Pin có thể cấp thêm điện cho máy khi đã cắm sạc. Khi phát hiện dòng điện đi ra từ pin, Mac Power vẽ mũi tên cam **Xả pin** nhập với nguồn từ bộ sạc. Hãy so sánh **Nguồn vào** và **Máy dùng** qua vài lần cập nhật. [Xem cách ứng dụng xác định chiều dòng điện](Sources/MacPower/PowerDiagram.swift).

### Có đo được điện tiêu thụ tại ổ cắm không?

Mac Power đo công suất điện một chiều tại đầu vào của MacBook. Để tính cả hao phí của bộ sạc, bạn cần đồng hồ đo điện tại ổ cắm.

### Vì sao nhiệt độ CPU khác ứng dụng khác?

Mac Power mặc định lấy trung bình các cảm biến CPU hợp lệ. Chọn cảm biến nóng nhất, tính cả linh kiện khác hoặc lấy mẫu vào thời điểm khác sẽ cho kết quả khác. [Xem cách chọn cảm biến](docs/measurements.md#temperature).

### Có cần quyền quản trị hoặc lưu lịch sử ra ổ đĩa không?

Ứng dụng chạy với quyền người dùng, giữ tối đa một giờ dữ liệu trong RAM và xóa lịch sử khi thoát. Tùy chọn hiển thị vẫn được lưu. Tiến trình đo linh kiện chỉ chạy khi mở tab Điện hoặc lấy một mẫu từ Terminal.

### Mac Power có tốn CPU và RAM không?

Trong lần đo 45 giây trên M2 Pro có 32 GB RAM, bản 1.6 dùng trung bình **0,84% một lõi CPU** và **14 MB RAM** khi chỉ hiện thanh menu, trước lần mở bảng đầu tiên. [Xem kết quả từng tab và giới hạn phép đo](docs/measurements.md#resource-usage).

## Đóng góp

[Nguyen Tran](https://github.com/nguyentran4896) duy trì dự án theo [giấy phép MIT](LICENSE). Khi [báo lỗi cảm biến](https://github.com/nguyentran4896/MacPower/issues/new), hãy ghi loại chip, phiên bản macOS và chỉ số gặp lỗi. Vui lòng ẩn số sê-ri và đường dẫn cá nhân. [macmon](Vendor/macmon/LICENSE) có giấy phép MIT riêng.
