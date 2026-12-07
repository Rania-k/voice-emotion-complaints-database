import pathlib
import subprocess
import sys

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DataError, IntegrityError, ProgrammingError

from app.extensions import db
from app.models import Complaint, Department, DetectionResults, StudentProfile, User
from app.seed import seed_demo_data

ROOT = pathlib.Path(__file__).resolve().parents[1]


def _student(email="a@x.test", sid="S1"):
    dept = Department.query.filter_by(dept_name="Computing").first() or Department(dept_name="Computing")
    u = User(email=email, role="student", password_hash="x")
    db.session.add_all([dept, u])
    db.session.flush()
    db.session.add(StudentProfile(user_id=u.user_id, full_name="A", id_number=sid, dept_id=dept.dept_id))
    db.session.flush()
    return u



def test_all_16_tables_exist(app):
    names = set(db.inspect(db.engine).get_table_names())

    # Exclude Alembic's migration-tracking table
    application_tables = names - {"alembic_version"}

    assert len(application_tables) == 16
    assert {
        "complaint",
        "detection_results",
        "priority_alert",
    } <= application_tables



def test_email_is_unique(app):
    db.session.add_all([User(email="dup@x.test", role="student", password_hash="x"),
                        User(email="dup@x.test", role="student", password_hash="x")])
    with pytest.raises(IntegrityError):
        db.session.flush()


def test_student_id_is_unique(app):
    _student("a@x.test", "S1")
    with pytest.raises(IntegrityError):
        _student("b@x.test", "S1")


def test_enum_rejects_unknown_status(app):
    with pytest.raises((DataError, ProgrammingError, IntegrityError)):
        db.session.execute(text("INSERT INTO complaint (detect_id, user_id, complaint_status) "
                                "VALUES (1, 1, 'lost')"))


def test_foreign_keys_are_enforced(app):
    db.session.add(DetectionResults(rec_id=999_999, user_id=999_999, primary_emo="sad"))
    with pytest.raises(IntegrityError):
        db.session.flush()


def test_seed_and_analytics_queries_run(app):
    seed_demo_data(n_students=10, n_complaints=80)
    assert Complaint.query.count() == 80
    raw = db.engine.raw_connection()
    try:
        cur = raw.cursor()
        cur.execute((ROOT / "sql" / "views.sql").read_text())
        blocks = (ROOT / "sql" / "analytics.sql").read_text().split("-- name: ")[1:]
        assert len(blocks) == 7
        for block in blocks:
            cur.execute(block.split("\n", 1)[1])
            cur.fetchall()
        raw.commit()
    finally:
        raw.close()


def test_schema_sql_is_up_to_date():
    before = (ROOT / "schema" / "schema.sql").read_text()
    subprocess.run([sys.executable, str(ROOT / "scripts" / "export_schema.py")], check=True)
    assert (ROOT / "schema" / "schema.sql").read_text() == before, "run scripts/export_schema.py and commit"


def test_role_check_constraint(app):
    db.session.add(User(email="x@x.test", role="superuser", password_hash="x"))
    with pytest.raises(IntegrityError):
        db.session.flush()


def test_one_profile_per_user(app):
    u = _student("a@x.test", "S1")
    db.session.add(StudentProfile(user_id=u.user_id, full_name="dup", id_number="S2",
                                  dept_id=Department.query.first().dept_id))
    with pytest.raises(IntegrityError):
        db.session.flush()
