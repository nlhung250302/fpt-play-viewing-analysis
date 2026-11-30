# fpt-play-viewing-analysis

Phân tích hành vi xem của khách hàng FPT Play Box
> Phân tích hơn 900.000 dòng log của 1.690 hộp FPT Play Box (TV trực tiếp và VOD) để hiểu khách hàng xem gì, xem khi nào, và đề xuất hành động cụ thể cho đội nội dung và chăm sóc khách hàng.
Công cụ: Python (pandas, matplotlib), Excel
![Dashboard](images/dashboard.png)
---
1. Bài toán kinh doanh
Doanh thu của dịch vụ truyền hình internet phụ thuộc vào việc khách giữ gói cước và dùng nhiều dịch vụ. Dự án này trả lời 5 câu hỏi:
Khách xem TV trực tiếp hay xem phim theo yêu cầu (VOD) nhiều hơn?
Khách xem vào khung giờ nào?
Kênh và phim nào được yêu thích? Kênh nào bị lướt qua nhanh?
Khách mới có hành vi khác khách lâu năm không?
Các tính năng (tua lại, lịch phát sóng, yêu thích...) có được dùng không?

2. Dữ liệu
File	Nội dung
`logt21` đến `logt32` (7 file, hơn 670 MB)	Nhật ký thao tác trên hộp: mỗi dòng là một hành động (đổi kênh, mở phim, tìm kiếm...)
`user_info.txt`	Mã hộp (MAC) và số ngày hộp đã là khách hàng (thời gian gắn bó)
Các trường chính trong log:
`Event`: loại hành động (StartChannel, StopChannel, StartVOD, StopVOD, SearchVOD...)
`Mac`: mã hộp, dùng làm đơn vị phân tích
`BoxTime`: thời điểm ghi log
`ItemName`: tên kênh hoặc phim
`Duration`, `RealTimePlaying`: thời gian xem
Lưu ý khi đọc dữ liệu:
Mỗi dòng log là một Python dictionary kiểu cũ nên cần đọc bằng `ast.literal_eval`.
Với kênh TV, `Duration` là số giây xem kênh đó. Với VOD, `Duration` là độ dài cả tập phim, còn `RealTimePlaying` mới là thời gian khách thực sự xem. Mình kiểm tra bằng cách so sánh các cột với nhau.
Mã hộp trong `user_info.txt` có tiền tố `FBOX`, cần bỏ đi để nối với log (khớp 100%).
> Dữ liệu gốc không được đưa lên repo này. Mã MAC đã được loại bỏ khỏi các file kết quả.

3. Làm sạch dữ liệu
Bước	Lý do	Kết quả
Bỏ dòng trùng lặp	Một hành động bị ghi hai lần làm số liệu phồng lên	914.060 → 901.041 dòng
Giữ khoảng 03/02–13/03/2016	Phần lớn dữ liệu nằm trong khoảng này. Một số ít dòng có ngày sai (08/2015, 07–10/2016, 02/2017) do đồng hồ hộp sai	còn 888.300 dòng
Bỏ lượt xem dài hơn 12 giờ	Thường là TV bật quên tắt (có lượt dài tới 19 ngày), kéo lệch giá trị trung bình	
VOD chỉ giữ lượt có `RealTimePlaying` > 0	Lượt không có thời gian xem thực không có ý nghĩa	
Sau khi làm sạch: 232.193 lượt xem TV, 40.910 lượt xem VOD, 1.690 hộp.

4. Phát hiện chính
4.1. TV vẫn là chủ đạo, nhưng VOD đã phổ biến
TV chiếm 73,9% giờ xem (40.179 giờ), VOD chiếm 26,1% (14.155 giờ).
1.140 trên 1.690 hộp (khoảng 67%) từng xem VOD.

4.2. Giờ vàng là 19h–22h
Lúc 21h có 3.668 giờ xem TV, trong khi 4h sáng chỉ 444 giờ (gấp khoảng 8 lần).
VOD cũng đạt đỉnh ở khung giờ này.
![Heatmap giờ xem TV](images/heatmap_tv.png)
> Tuần 08/02/2016 là Tết Nguyên Đán, nên so sánh giữa các thứ trong tuần dễ bị nhiễu. Mình không đưa ra kết luận về “thứ nào xem nhiều nhất”.

4.3. Gần một nửa lượt xem TV là “lướt kênh”
46% lượt xem TV kéo dài tối đa 10 giây (zapping).
Kênh giữ chân tốt: VTC7 và VTV1 HD chỉ khoảng 22–24% lượt bị lướt qua.
Kênh bị lướt qua nhiều: VTV2 (49%), Hà Nội 1 (62%), Travel & Living (66%).
Nhiều giờ xem nhất: VTV3 HD (3.400 giờ), VTV1 HD (3.346 giờ), VTC7 (3.019 giờ).
VĨNH LONG 1 là kênh địa phương nhưng có 911 hộp xem, nhiều hơn nhiều kênh quốc gia.

4.4. VOD: phim bộ Hoa ngữ và anime dài tập
Nhiều giờ xem nhất: Hội Nữ Sát Thủ (331 giờ), Đảo Hải Tặc (198 giờ), Naruto (157 giờ).
Đảo Hải Tặc và Naruto có nhiều lượt play nhưng chỉ từ khoảng 70 hộp: một nhóm fan trung thành xem đi xem lại.
Theo nước sản xuất, Trung Quốc dẫn đầu về giờ xem (3.034 giờ). Nhật Bản có nhiều lượt play nhất (9.606) nhưng chỉ khoảng 12 phút mỗi lượt, còn phim Trung Quốc khoảng 23 phút mỗi lượt.

4.5. Khách mới xem VOD ít hơn và lướt kênh nhiều hơn
Nhóm	Số hộp	Giờ VOD trung bình	% lượt TV là zapping	Ngày hoạt động trung bình
Dưới 3 tháng	487	6,3	42%	12,5
3–6 tháng	235	8,6	37%	14,0
6–12 tháng	516	8,7	35%	14,6
Trên 12 tháng	478	9,7	35%	16,3
Lưu ý: tổng giờ xem gần như không thay đổi theo thời gian gắn bó (hệ số Spearman khoảng 0,09). Khác biệt nằm ở cách xem, không phải lượng xem.

4.6. Phân khúc khách hàng
10% hộp xem nhiều nhất (165 hộp) tạo ra 33% tổng giờ xem.
69 hộp (4%) hầu như không xem gì: nhóm có nguy cơ rời bỏ.
Theo kiểu xem: 816 hộp chủ yếu xem TV (dưới 10% giờ là VOD), 476 hộp pha trộn, 355 hộp mê VOD (từ 50% giờ là VOD). Hai nhóm sau hoạt động khoảng 17,5 ngày, so với 12,2 ngày của nhóm chủ yếu xem TV (tương quan, chưa chứng minh nguyên nhân).

4.7. Tính năng nào được dùng?
Tính năng	% hộp từng dùng
Timeshift (tua lại chương trình)	37,5%
Tìm kiếm VOD	32,1%
Lịch phát sóng	24,4%
EPG	19,7%
Yêu thích	12,1%
PiP	3,6%
Nhắc lịch	2,6%
Lỗi lấy khóa bản quyền (DRM): 68 trên 5.123 lần (khoảng 1,3%).

5. Đề xuất
Tập trung vào khung 19h–22h: đẩy phim mới, thông báo và khuyến mãi vào khung này; tránh bảo trì hệ thống lúc này.
Giảm lướt kênh: thử gợi ý chương trình đang hay ngay màn hình chuyển kênh, ưu tiên các kênh có tỉ lệ zapping cao.
Chương trình làm quen 30 ngày đầu: nhắc khách mới xem VOD theo gợi ý. Đây là giả thuyết, cần A/B test để kiểm chứng.
Ưu tiên nội dung có fan ổn định: phim bộ Hoa ngữ và anime dài tập khi mua bản quyền.
Theo dõi nhóm xem rất ít: liên hệ chăm sóc nhóm 69 hộp gần như không xem.
Xem lại PiP và Nhắc lịch: hầu như không ai dùng; hoặc làm dễ tìm hơn, hoặc không đầu tư thêm.

6. Hạn chế
Dữ liệu chỉ khoảng 6 tuần đầu năm 2016, có vẻ là một mẫu chứ không phải toàn bộ khách hàng. Log sau 01/03 thưa hơn nhiều (khoảng 9 nghìn dòng mỗi ngày so với 25–40 nghìn), nhiều khả năng do cách trích xuất, nên mình không kết luận về xu hướng giảm.
Không có thông tin gói cước, doanh thu hay thể loại kênh, nên không đo được tác động lên doanh thu.
Một hộp không bằng một người: một gia đình có thể có nhiều người xem.
Một số tên kênh bị ghi là `undefined` (1.331 lượt).
Các so sánh giữa nhóm là tương quan, không phải nguyên nhân.

Liên hệ
GitHub: nlhung250302
