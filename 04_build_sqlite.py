"""
04_build_sqlite.py
Nạp log FPT Play + user_info vào SQLite để viết truy vấn SQL.

Cách chạy:
    python 04_build_sqlite.py <thư_mục_chứa_logt*.txt_và_user_info.txt> <đường_dẫn_file_db>
Ví dụ:
    python 04_build_sqlite.py data/ data/fpt_play.db

Quyền riêng tư: mã MAC (mã thiết bị của khách) được băm thành box_id 10 ký tự
trước khi lưu, nên file .db không chứa MAC gốc. Dù vậy, KHÔNG đưa file .db lên
GitHub (nặng, và là dữ liệu của công ty): hãy thêm *.db vào .gitignore.
"""
import ast
import glob
import hashlib
import os
import sqlite3
import sys

data_dir, db_path = sys.argv[1], sys.argv[2]

KEEP = ["Event", "AppName", "ItemName", "Mac", "BoxTime", "Duration",
        "RealTimePlaying", "ElapsedTimePlaying", "Session", "PublishCountry"]


def box_id(mac: str) -> str:
    # upper(): user_info có vài mã viết thường, log viết hoa -> chuẩn hóa để nối được
    return hashlib.sha1(mac.strip().upper().encode()).hexdigest()[:10]


def to_ts(s):
    # '2016:02:12:12:46:23:663' -> '2016-02-12 12:46:23.663'
    # Giữ mili-giây: nếu cắt bỏ, các lượt khác nhau trong cùng 1 giây sẽ bị coi nhầm là trùng.
    p = s.split(":")
    return f"{p[0]}-{p[1]}-{p[2]} {p[3]}:{p[4]}:{p[5]}.{p[6]}"


def num(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


if os.path.exists(db_path):
    os.remove(db_path)
con = sqlite3.connect(db_path)
con.executescript("""
CREATE TABLE raw_events (
    box_id TEXT, event TEXT, app TEXT, item_name TEXT, box_time TEXT,
    duration REAL, real_time REAL, elapsed REAL, session TEXT, country TEXT
);
CREATE TABLE user_info (box_id TEXT PRIMARY KEY, tenure_days INTEGER);
""")

total = 0
for f in sorted(glob.glob(os.path.join(data_dir, "logt*.txt"))):
    batch = []
    with open(f, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            try:
                d = ast.literal_eval(line)
                ts = to_ts(d["BoxTime"])
            except Exception:
                continue  # bỏ dòng hỏng
            batch.append((
                box_id(d["Mac"]), d.get("Event"), d.get("AppName"), d.get("ItemName"), ts,
                num(d.get("Duration")), num(d.get("RealTimePlaying")),
                num(d.get("ElapsedTimePlaying")), d.get("Session"), d.get("PublishCountry"),
            ))
            if len(batch) >= 50000:
                con.executemany("INSERT INTO raw_events VALUES (?,?,?,?,?,?,?,?,?,?)", batch)
                total += len(batch)
                batch = []
    if batch:
        con.executemany("INSERT INTO raw_events VALUES (?,?,?,?,?,?,?,?,?,?)", batch)
        total += len(batch)
    print(os.path.basename(f), "xong, tổng dòng đã nạp:", total, flush=True)

# user_info: 'FBOXB046FCB79E0B<TAB>20' -> bỏ tiền tố FBOX (không phân biệt hoa/thường) rồi băm giống log.
# Một số mã hộp xuất hiện nhiều lần với số ngày khác nhau (hộp bị đăng ký lại) -> giữ số ngày LỚN NHẤT.
rows = []
with open(os.path.join(data_dir, "user_info.txt"), encoding="utf-8", errors="replace") as fh:
    next(fh)  # bỏ dòng tiêu đề
    for line in fh:
        parts = line.strip().split("\t")
        if len(parts) == 2:
            mac = parts[0][4:] if parts[0].upper().startswith("FBOX") else parts[0]
            rows.append((box_id(mac), int(parts[1])))
best = {}
for b, d in rows:
    best[b] = max(d, best.get(b, d))
con.executemany("INSERT INTO user_info VALUES (?,?)", best.items())

con.execute("CREATE INDEX idx_raw_event ON raw_events(event)")
con.commit()
con.close()
print("Hoàn tất:", db_path)
