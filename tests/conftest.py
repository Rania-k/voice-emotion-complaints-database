import os

import pytest
from sqlalchemy import text

from app import create_app
from app.extensions import db

TEST_DB = os.getenv("TEST_DATABASE_URL")
pytestmark = pytest.mark.skipif(not TEST_DB, reason="set TEST_DATABASE_URL to a throwaway Postgres database")


def _drop_views():
    with db.engine.begin() as conn:
        conn.execute(text("DROP VIEW IF EXISTS v_triage_queue, v_resolution_times"))


@pytest.fixture()
def app():
    if not TEST_DB:
        pytest.skip("set TEST_DATABASE_URL to a throwaway Postgres database")
    app = create_app(TEST_DB)
    with app.app_context():
        _drop_views()
        db.drop_all()
        with db.engine.begin() as conn:  # leftover enum types from earlier runs
            for t in ("gender_enum", "priority_level_enum", "complaint_status_enum", "alert_status_enum"):
                conn.execute(text(f"DROP TYPE IF EXISTS {t} CASCADE"))
        db.create_all()
        yield app
        db.session.remove()
        _drop_views()
        db.drop_all()
