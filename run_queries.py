"""run_queries.py - chạy toàn bộ queries.sql và in kết quả ra màn hình.
Chạy: python run_queries.py <file_db> <file_queries.sql>
Ví dụ: python sql/run_queries.py data/fpt_play.db sql/queries.sql
(Có thể dùng DB Browser for SQLite - miễn phí - để mở file .db và chạy từng truy vấn bằng giao diện.)
"""
import sqlite3, re, sys
con=sqlite3.connect(sys.argv[1])
sql=open(sys.argv[2],encoding='utf-8').read()
# tách theo các khối có tiêu đề Qn / BONUS / PHẦN 0
blocks=re.split(r'\n(?=-- =+\n-- (?:Q\d+|BONUS|PHẦN 0))',sql)
for b in blocks:
    title=re.search(r'-- (Q\d+\..*|BONUS.*|PHẦN 0.*)',b)
    t=title.group(1) if title else '?'
    if t.startswith('PHẦN 0'):
        con.executescript(b); print('== views OK'); continue
    q=re.sub(r'(?m)^--.*$','',b).strip().rstrip(';')
    if not q: continue
    cur=con.execute(q)
    rows=cur.fetchall(); cols=[d[0] for d in cur.description]
    print('\n==',t[:70]); print(cols)
    for r in rows[:(35 if t.startswith('BONUS') else 14)]: print(r)
