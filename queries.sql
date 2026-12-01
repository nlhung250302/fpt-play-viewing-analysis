-- =====================================================================
-- FPT PLAY BOX: TRUY VẤN SQL (SQLite)
-- Chạy sau khi đã tạo database bằng 04_build_sqlite.py
-- Mở bằng: sqlite3 fpt_play.db   (hoặc DB Browser for SQLite)
-- =====================================================================


-- =====================================================================
-- PHẦN 0. LÀM SẠCH DỮ LIỆU BẰNG SQL (chạy phần này trước)
-- Mỗi view là một "bước lọc". Các truy vấn phía dưới chỉ đọc từ view,
-- nên quy tắc làm sạch nằm ở một chỗ duy nhất.
-- =====================================================================

-- Bước 1: bỏ dòng trùng + giữ cửa sổ thời gian 03/02/2016 - 13/03/2016
-- (ngày nằm ngoài cửa sổ là do đồng hồ hộp bị sai)
DROP VIEW IF EXISTS events;
CREATE VIEW events AS
SELECT DISTINCT *
FROM raw_events
WHERE box_time >= '2016-02-03' AND box_time < '2016-03-14';

-- Bước 2: lượt xem TV. Bỏ lượt dài hơn 12 giờ (thường là TV bật quên tắt)
DROP VIEW IF EXISTS tv_views;
CREATE VIEW tv_views AS
SELECT box_id,
       item_name                                   AS channel,
       box_time,
       CAST(strftime('%H', box_time) AS INTEGER)   AS hour,
       duration                                    AS secs,
       CASE WHEN duration <= 10 THEN 1 ELSE 0 END  AS is_zap   -- lướt qua <= 10 giây
FROM events
WHERE event = 'StopChannel'
  AND duration BETWEEN 0 AND 12 * 3600;

-- Bước 3: lượt xem VOD. Với VOD, real_time mới là thời gian xem thật
-- (duration là độ dài cả tập phim). Chỉ giữ lượt có thời gian xem hợp lệ.
DROP VIEW IF EXISTS vod_views;
CREATE VIEW vod_views AS
SELECT box_id,
       item_name                                   AS title,
       country,
       box_time,
       CAST(strftime('%H', box_time) AS INTEGER)   AS hour,
       real_time                                   AS secs,
       MIN(1.0, elapsed * 1.0 / duration)          AS completion   -- tỉ lệ xem hết, tối đa 100%
FROM events
WHERE event = 'StopVOD'
  AND real_time > 0 AND real_time <= 12 * 3600;

-- Bước 4: bảng tổng hợp theo từng hộp (mỗi hộp một dòng)
DROP VIEW IF EXISTS box_summary;
CREATE VIEW box_summary AS
WITH tv AS (
    SELECT box_id, SUM(secs) / 3600.0 AS tv_h, AVG(is_zap) AS zap_rate
    FROM tv_views GROUP BY box_id
), vod AS (
    SELECT box_id, SUM(secs) / 3600.0 AS vod_h
    FROM vod_views GROUP BY box_id
), act AS (
    SELECT box_id, COUNT(DISTINCT date(box_time)) AS active_days
    FROM events GROUP BY box_id
)
SELECT a.box_id,
       a.active_days,
       COALESCE(tv.tv_h, 0)                      AS tv_h,
       COALESCE(vod.vod_h, 0)                    AS vod_h,
       COALESCE(tv.tv_h, 0) + COALESCE(vod.vod_h, 0) AS total_h,
       tv.zap_rate,
       u.tenure_days
FROM act a
LEFT JOIN tv  ON tv.box_id  = a.box_id
LEFT JOIN vod ON vod.box_id = a.box_id
LEFT JOIN user_info u ON u.box_id = a.box_id;


-- =====================================================================
-- Q1. Tổng quan: xem TV hay xem VOD nhiều hơn?  (câu hỏi 1)
-- Kỹ thuật: CTE, JOIN, tính phần trăm
-- =====================================================================
WITH t AS (SELECT SUM(secs) / 3600.0 AS h, COUNT(*) AS n, COUNT(DISTINCT box_id) AS boxes FROM tv_views),
     v AS (SELECT SUM(secs) / 3600.0 AS h, COUNT(*) AS n, COUNT(DISTINCT box_id) AS boxes FROM vod_views),
     b AS (SELECT COUNT(DISTINCT box_id) AS boxes FROM events)
SELECT ROUND(t.h)                              AS gio_xem_tv,
       ROUND(v.h)                              AS gio_xem_vod,
       ROUND(100.0 * t.h / (t.h + v.h), 1)     AS pct_gio_tv,
       t.n                                     AS luot_xem_tv,
       v.n                                     AS luot_xem_vod,
       b.boxes                                 AS tong_so_hop,
       v.boxes                                 AS so_hop_tung_xem_vod,
       ROUND(100.0 * v.boxes / b.boxes, 1)     AS pct_hop_tung_xem_vod
FROM t, v, b;


-- =====================================================================
-- Q2. Giờ nào xem nhiều nhất?  (câu hỏi 2)
-- Kỹ thuật: UNION ALL, GROUP BY, conditional aggregation
-- =====================================================================
SELECT hour                                                             AS gio,
       ROUND(SUM(CASE WHEN src = 'TV'  THEN secs ELSE 0 END) / 3600.0)  AS gio_xem_tv,
       ROUND(SUM(CASE WHEN src = 'VOD' THEN secs ELSE 0 END) / 3600.0)  AS gio_xem_vod
FROM (
    SELECT hour, secs, 'TV'  AS src FROM tv_views
    UNION ALL
    SELECT hour, secs, 'VOD' AS src FROM vod_views
)
GROUP BY hour
ORDER BY hour;


-- =====================================================================
-- Q3. Top 10 kênh theo giờ xem, và mỗi kênh chiếm bao nhiêu % tổng?  (câu hỏi 3)
-- Kỹ thuật: window function RANK() và SUM() OVER ()
-- =====================================================================
SELECT RANK() OVER (ORDER BY SUM(secs) DESC)                       AS hang,
       channel,
       ROUND(SUM(secs) / 3600.0)                                   AS gio_xem,
       COUNT(DISTINCT box_id)                                      AS so_hop,
       ROUND(100.0 * SUM(secs) / SUM(SUM(secs)) OVER (), 1)        AS pct_tong_gio_tv
FROM tv_views
GROUP BY channel
ORDER BY hang
LIMIT 10;


-- =====================================================================
-- Q4. Kênh nào bị "lướt qua" nhiều nhất? (zapping)  (câu hỏi 3)
-- Chỉ xét kênh có từ 1.000 lượt xem để con số đáng tin.
-- Kỹ thuật: GROUP BY + HAVING (HAVING lọc SAU khi gom nhóm, WHERE lọc TRƯỚC)
-- =====================================================================
SELECT channel,
       COUNT(*)                                  AS luot_xem,
       COUNT(DISTINCT box_id)                    AS so_hop,
       ROUND(100.0 * AVG(is_zap), 1)             AS pct_zapping,
       ROUND(AVG(secs) / 60.0, 1)                AS phut_tb_moi_luot
FROM tv_views
WHERE channel <> 'undefined'      -- loại tên kênh bị ghi lỗi
GROUP BY channel
HAVING COUNT(*) >= 1000
ORDER BY pct_zapping DESC
LIMIT 10;


-- =====================================================================
-- Q5. Mỗi kênh có "giờ cao điểm" riêng là mấy giờ?  (câu hỏi 2 + 3)
-- Kỹ thuật: CTE + ROW_NUMBER() OVER (PARTITION BY ...) để lấy "dòng đứng đầu mỗi nhóm"
-- =====================================================================
WITH by_hour AS (
    SELECT channel, hour, SUM(secs) / 3600.0 AS gio_xem
    FROM tv_views
    WHERE channel IN (SELECT channel FROM tv_views GROUP BY channel
                      ORDER BY SUM(secs) DESC LIMIT 10)      -- 10 kênh nhiều giờ nhất
    GROUP BY channel, hour
), ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY channel ORDER BY gio_xem DESC) AS rn
    FROM by_hour
)
SELECT channel, hour AS gio_cao_diem, ROUND(gio_xem) AS gio_xem_luc_do
FROM ranked
WHERE rn = 1
ORDER BY gio_xem DESC;


-- =====================================================================
-- Q6. Top phim VOD: ai xem nhiều, và fan có trung thành không?  (câu hỏi 3)
-- "luot_play_moi_hop" cao = một nhóm nhỏ fan xem đi xem lại nhiều tập
-- =====================================================================
SELECT title                                      AS phim,
       COUNT(*)                                   AS luot_play,
       COUNT(DISTINCT box_id)                     AS so_hop,
       ROUND(1.0 * COUNT(*) / COUNT(DISTINCT box_id), 1) AS luot_play_moi_hop,
       ROUND(SUM(secs) / 3600.0)                  AS gio_xem,
       ROUND(100.0 * AVG(completion), 0)          AS pct_xem_het_tb
FROM vod_views
GROUP BY title
ORDER BY SUM(secs) DESC
LIMIT 10;


-- =====================================================================
-- Q7. Khách mới có khác khách lâu năm không?  (câu hỏi 4)
-- Kỹ thuật: JOIN với user_info, CASE WHEN chia nhóm, AVG theo nhóm
-- =====================================================================
SELECT CASE WHEN tenure_days <= 90  THEN '1. Dưới 3 tháng'
            WHEN tenure_days <= 180 THEN '2. 3-6 tháng'
            WHEN tenure_days <= 365 THEN '3. 6-12 tháng'
            ELSE                         '4. Trên 12 tháng' END AS nhom_gan_bo,
       COUNT(*)                          AS so_hop,
       ROUND(AVG(active_days), 1)        AS ngay_hoat_dong_tb,
       ROUND(AVG(total_h), 1)            AS tong_gio_tb,
       ROUND(AVG(vod_h), 1)              AS gio_vod_tb,
       ROUND(100.0 * AVG(zap_rate), 1)   AS pct_zapping_tb
FROM box_summary
WHERE tenure_days IS NOT NULL
GROUP BY nhom_gan_bo
ORDER BY nhom_gan_bo;


-- =====================================================================
-- Q8. Nguyên tắc 80/20: 10% hộp xem nhiều nhất tạo ra bao nhiêu % giờ xem?  (câu hỏi 4)
-- Kỹ thuật: NTILE(10) chia hộp thành 10 nhóm đều nhau theo mức xem
-- =====================================================================
WITH decile AS (
    SELECT total_h,
           NTILE(10) OVER (ORDER BY total_h DESC) AS nhom   -- nhóm 1 = xem nhiều nhất
    FROM box_summary
    WHERE total_h > 0
)
SELECT nhom                                            AS nhom_10pct,
       COUNT(*)                                        AS so_hop,
       ROUND(SUM(total_h))                             AS tong_gio,
       ROUND(100.0 * SUM(total_h) / SUM(SUM(total_h)) OVER (), 1) AS pct_tong_gio,
       ROUND(100.0 * SUM(SUM(total_h)) OVER (ORDER BY nhom)
                   / SUM(SUM(total_h)) OVER (), 1)     AS pct_tich_luy
FROM decile
GROUP BY nhom
ORDER BY nhom;


-- =====================================================================
-- Q9. Phân loại khách theo kiểu xem  (câu hỏi 4)
-- Kỹ thuật: CASE WHEN trong CTE, rồi GROUP BY trên cột vừa tạo
-- =====================================================================
WITH typed AS (
    SELECT *,
           CASE WHEN total_h = 0                    THEN '0. Không xem'
                WHEN vod_h / total_h >= 0.5         THEN '3. Mê VOD (từ 50% giờ là VOD)'
                WHEN vod_h / total_h >= 0.1         THEN '2. Pha trộn'
                ELSE                                     '1. Chủ yếu TV (dưới 10% VOD)' END AS kieu
    FROM box_summary
)
SELECT kieu,
       COUNT(*)                         AS so_hop,
       ROUND(AVG(total_h), 1)           AS gio_xem_tb,
       ROUND(AVG(active_days), 1)       AS ngay_hoat_dong_tb,
       ROUND(AVG(tenure_days))          AS ngay_gan_bo_tb
FROM typed
GROUP BY kieu
ORDER BY kieu;


-- =====================================================================
-- Q10. Phễu VOD: khách "rơi rụng" ở bước nào?  (câu hỏi 1)
-- Đếm số phiên xem (session) đi qua từng bước.
-- Kỹ thuật: COUNT(DISTINCT), CASE để gán thứ tự bước
-- =====================================================================
SELECT CASE event WHEN 'EnterVOD'        THEN '1. Vào mục VOD'
                  WHEN 'EnterFolderVOD'  THEN '2. Mở thư mục phim'
                  WHEN 'EnterDetailVOD'  THEN '3. Xem trang chi tiết'
                  WHEN 'StartVOD'        THEN '4. Bắt đầu phát'
                  WHEN 'StopVOD'         THEN '5. Kết thúc xem' END AS buoc,
       COUNT(DISTINCT session)          AS so_phien,
       COUNT(DISTINCT box_id)           AS so_hop
FROM events
WHERE event IN ('EnterVOD','EnterFolderVOD','EnterDetailVOD','StartVOD','StopVOD')
GROUP BY event
ORDER BY buoc;


-- =====================================================================
-- Q11. Tính năng nào được dùng?  (câu hỏi 5)
-- Mẫu số là TỔNG số hộp hoạt động, tính bằng subquery.
-- =====================================================================
SELECT CASE event WHEN 'StartTimeshift' THEN 'Timeshift (tua lại)'
                  WHEN 'SearchVOD'      THEN 'Tìm kiếm VOD'
                  WHEN 'Show schedule'  THEN 'Lịch phát sóng'
                  WHEN 'ShowEPG'        THEN 'EPG'
                  WHEN 'InsertFavorite' THEN 'Yêu thích'
                  WHEN 'PiPSwitch'      THEN 'PiP'
                  WHEN 'SetAlarm'       THEN 'Nhắc lịch' END AS tinh_nang,
       COUNT(DISTINCT box_id)           AS so_hop_da_dung,
       ROUND(100.0 * COUNT(DISTINCT box_id)
             / (SELECT COUNT(DISTINCT box_id) FROM events), 1) AS pct_hop
FROM events
WHERE event IN ('StartTimeshift','SearchVOD','Show schedule','ShowEPG',
                'InsertFavorite','PiPSwitch','SetAlarm')
GROUP BY event
ORDER BY pct_hop DESC;


-- =====================================================================
-- BONUS. Giờ xem TV theo ngày, kèm đường trung bình trượt 7 ngày
-- Kỹ thuật: window function với khung ROWS BETWEEN (làm mượt dữ liệu theo ngày)
-- Lưu ý: tuần 08/02/2016 là Tết nên có biến động bất thường.
-- =====================================================================
WITH daily AS (
    SELECT date(box_time) AS ngay, SUM(secs) / 3600.0 AS gio_tv
    FROM tv_views
    GROUP BY date(box_time)
)
SELECT ngay,
       ROUND(gio_tv)                                                     AS gio_tv,
       ROUND(AVG(gio_tv) OVER (ORDER BY ngay ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)) AS tb_truot_7_ngay
FROM daily
ORDER BY ngay;
