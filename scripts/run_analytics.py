"""Run every query in sql/analytics.sql and print the results as Markdown tables.

    python scripts/run_analytics.py            # uses DATABASE_URL
"""
import os
import pathlib

import psycopg
from dotenv import load_dotenv

load_dotenv()
ROOT = pathlib.Path(__file__).resolve().parents[1]
url = os.getenv("DATABASE_URL", "postgresql://postgres:postgres@localhost:5432/emotion_complaints")

with psycopg.connect(url) as conn, conn.cursor() as cur:
    cur.execute((ROOT / "sql" / "views.sql").read_text())
    for block in (ROOT / "sql" / "analytics.sql").read_text().split("-- name: ")[1:]:
        name, sql = block.split("\n", 1)
        cur.execute(sql)
        cols = [d.name for d in cur.description]
        rows = cur.fetchall()
        print(f"\n### {name.strip()}\n")
        print("| " + " | ".join(cols) + " |")
        print("|" + "---|" * len(cols))
        for r in rows[:12]:
            print("| " + " | ".join("" if v is None else str(v) for v in r) + " |")
        if len(rows) > 12:
            print(f"\n_{len(rows) - 12} more rows_")
