# Voice-Emotion Complaint System: Database

**A PostgreSQL schema for a voice-complaint triage system. It tracks each complaint from the uploaded recording, through model inference and Student Affairs case handling, to the student's feedback.**

16 tables · 4 ENUM types · 2 Alembic migrations · reporting views · 7 analytics queries · constraint tests that run on real PostgreSQL in CI.

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791) ![SQLAlchemy](https://img.shields.io/badge/SQLAlchemy-2.x-red) ![Alembic](https://img.shields.io/badge/migrations-Alembic-green) ![CI](https://github.com/Rania-k/voice-emotion-complaints-database/actions/workflows/ci.yml/badge.svg)

This is the data layer of my final-year project at Albukhary International University (2025). Students record a voice complaint, a 1D-CNN detects the emotion, and urgent cases (anger, fear, sadness) jump the queue for Student Affairs.

| Repo | |
|---|---|
| [voice-emotion-complaints-fullstack](https://github.com/Rania-k/voice-emotion-complaints-fullstack) | The complete app that uses this schema |
| speech-emotion-recognition-cnn *(coming soon)* | The emotion model that writes `detection_results` |
| **voice-emotion-complaints-database** (this one) | Schema, migrations, seed data, analytics |
| [voice-emotion-complaints-frontend](https://github.com/Rania-k/voice-emotion-complaints-frontend) | The UI as a static demo |

---

## Entity-relationship diagram

```mermaid
erDiagram
    department ||--o{ student_profile : "has"
    users ||--o| student_profile : "has profile"
    users ||--o{ auth_sessions : "logs in"
    users ||--o{ audio_rec : "uploads"
    audio_rec ||--o| preprocessing_results : "cleaned"
    audio_rec ||--o| feature_vectors : "described by"
    audio_rec ||--o{ detection_results : "scored as"
    ml_model ||--o{ detection_results : "produced"
    detection_results ||--o| complaint : "opens"
    detection_results ||--o{ priority_alert : "raises"
    complaint ||--o| case_report : "PDF"
    complaint ||--o{ case_history : "audit trail"
    complaint ||--o{ notifications : "notifies"
    users ||--o{ notifications : "receives"
    users ||--o{ case_history : "changed_by"
    audio_rec ||--o{ user_feedback : "rated"
    complaint ||--o{ user_feedback : "about"
    audio_rec ||--o{ chat_response : "bot reply"

    users {
        int user_id PK
        varchar email UK
        varchar password_hash
        varchar role "CHECK student|admin"
        timestamp last_login
        bool is_active
    }
    student_profile {
        int profile_id PK
        int user_id FK, UK
        varchar id_number UK
        enum gender
        int dept_id FK
    }
    audio_rec {
        int rec_id PK
        int user_id FK
        varchar processing_status
        timestamp upload_time
    }
    detection_results {
        int detect_id PK
        int rec_id FK
        int user_id FK
        varchar primary_emo
        json detected_emos "label -> probability"
        varchar severity_level
        int model_id FK
    }
    complaint {
        int complaint_id PK
        int detect_id FK
        int user_id FK
        enum priority_level "low|medium|high"
        enum complaint_status "open..withdrawn"
        timestamp submit_date
        timestamp resolved_at
        text actions "admin reply"
    }
    priority_alert {
        int alert_id PK
        int detect_id FK
        enum alert_status "active|read"
    }
    case_history {
        int history_id PK
        int complaint_id FK
        int changed_by FK
        varchar field_changed
        text old_value
        text new_value
    }
```

A rendered version is in [`docs/erd.png`](docs/erd.png). Every column, type and constraint is listed in [`docs/DATA_DICTIONARY.md`](docs/DATA_DICTIONARY.md), which is generated from the models.

## How a complaint flows through the tables

```mermaid
flowchart LR
    U[users / student_profile] --> A[audio_rec]
    A --> P[preprocessing_results<br/>denoise, sample rate, timing]
    A --> F[feature_vectors<br/>MFCC summary, RMS, ZCR]
    A --> D[detection_results<br/>emotion probabilities JSON]
    M[ml_model<br/>version that scored it] --> D
    D --> C[complaint<br/>priority + status]
    D -->|high priority only| AL[priority_alert]
    C --> H[case_history<br/>who changed what, when]
    C --> N[notifications]
    C --> R[case_report<br/>PDF generated]
```

## Design decisions

| Decision | Why |
|---|---|
| **Detection is kept separate from the complaint** (`detection_results` → `complaint`) | Model output and case handling change independently. Re-scoring with a new model never rewrites a case's history, and `ml_model` records which model version produced each label. |
| **Full probability vector stored as JSON** (`detected_emos`) | The dashboard and the PDF show all five probabilities, and analysts can flag low-confidence predictions (see `model_confidence_by_emotion`). One JSON column is simpler than five sparse float columns. |
| **ENUM types for workflow states** | `complaint_status`, `priority_level` and `alert_status` are closed sets. The database rejects typos such as `'resolvd'` instead of the app silently storing them. |
| **Append-only `case_history`** | Every status change records the old value, new value, who made it and when. Student Affairs gets an audit trail, and resolution-time analytics become possible. |
| **Soft delete for withdrawals** (`status = 'withdrawn'`) | Withdrawn cases leave the dashboards but stay in the audit trail. |
| **Composite indexes that match the queries** | `(user_id, upload_time)` for a student's history, `(alert_status, alert_timestamp)` for the alert feed, `(user_id, sent_at)` for notification timelines. |
| **Raw audio not stored in the database** | Only derived features and labels are kept. The app deletes recordings after analysis by default. |

### Design review (migration `0002`)

When I published the project I reviewed the original schema and added migration [`0002`](migrations/versions/0002_integrity_constraints_and_fk_indexes.py):

- **Indexes on foreign keys used in joins** (`complaint.user_id`, `complaint.detect_id`, `priority_alert.detect_id`, ...). PostgreSQL doesn't index foreign keys automatically, so every dashboard join was a sequential scan.
- **`student_profile.user_id` is now UNIQUE.** The app assumes one profile per user, so the database now enforces it.
- **`department.dept_name` is now UNIQUE.** Registration does a get-or-create by name, and duplicate names caused races.
- **CHECK constraints** on `users.role` (`student` / `admin`) and `user_feedback.rating` (1 to 5).

Known trade-offs I left as they are: timestamps are `TIMESTAMP WITHOUT TIME ZONE` (stored in UTC by the app), and `auth_sessions`, `user_feedback` and `chat_response` are modelled but not used by the current UI.

## Quick start

```bash
git clone https://github.com/Rania-k/voice-emotion-complaints-database.git
cd voice-emotion-complaints-database
docker compose up -d                       # PostgreSQL 16 on localhost:5432
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env

flask --app app db upgrade                 # create the 16 tables (migrations 0001 + 0002)
flask --app app seed-demo                  # 60 synthetic students, 400 complaints
psql "$DATABASE_URL" -f sql/views.sql      # reporting views
python scripts/run_analytics.py            # run all analytics queries
pytest -q                                  # constraint and query tests (uses TEST_DATABASE_URL)
```

If you don't use Python, [`schema/schema.sql`](schema/schema.sql) is the plain PostgreSQL DDL: `psql -f schema/schema.sql`.

## Analytics examples

All queries are in [`sql/analytics.sql`](sql/analytics.sql). The results below come from the **synthetic** demo data (`seed-demo`), not real students.

**Is triage working? Resolution time by priority**

```sql
SELECT priority_level, COUNT(*) AS resolved,
       ROUND(AVG(hours_to_resolve)::numeric, 1) AS avg_hours,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY hours_to_resolve))::numeric, 1) AS median_hours,
       ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY hours_to_resolve))::numeric, 1) AS p90_hours
FROM v_resolution_times GROUP BY priority_level;
```

| priority_level | resolved | avg_hours | median_hours | p90_hours |
|---|---|---|---|---|
| high | 50 | 26.4 | 17.7 | 50.3 |
| medium | 43 | 47.4 | 25.2 | 119.7 |
| low | 14 | 90.5 | 88.6 | 195.7 |

**Which predictions should a human double-check?** (model confidence from the JSON column)

```sql
SELECT d.primary_emo, COUNT(*) AS detections,
       ROUND(AVG((d.detected_emos ->> d.primary_emo)::numeric) * 100, 1) AS avg_confidence_pct,
       COUNT(*) FILTER (WHERE (d.detected_emos ->> d.primary_emo)::numeric < 0.6) AS low_confidence
FROM detection_results d GROUP BY d.primary_emo ORDER BY detections DESC;
```

The other queries cover: emotion mix by department (window functions), weekly volume and high-priority share, the open alert backlog, students with repeated high-priority complaints in 30 days (candidates for proactive outreach), and the case audit trail. `v_triage_queue` gives the "what to pick up next" list, most urgent first.

## Tests

`tests/test_schema.py` runs against a real PostgreSQL database:

- all 16 tables are created
- unique email, unique student ID, one profile per user
- the ENUM rejects an unknown status, and the CHECK rejects an unknown role
- foreign keys are enforced
- the seed data loads and all 7 analytics queries plus the views run
- `schema/schema.sql` is in sync with the models

CI also checks that the migrations upgrade, downgrade and re-apply cleanly, and that `schema.sql` applies to an empty database.

## Repository layout

```
app/models/          SQLAlchemy models (source of truth)
app/seed.py          synthetic demo data
migrations/          Alembic: 0001 initial schema, 0002 integrity + FK indexes
schema/schema.sql    generated PostgreSQL DDL
sql/views.sql        v_triage_queue, v_resolution_times
sql/analytics.sql    7 labelled analytics queries
scripts/             export_schema.py, run_analytics.py
docs/                DATA_DICTIONARY.md
tests/               constraint and query tests (PostgreSQL)
```

## Team

Final-year project, Group 6, Albukhary International University (2025): **Rania Kherba**, S M Asiful Islam Saky, Ahmed Dugje Kadiri. MIT licence.
