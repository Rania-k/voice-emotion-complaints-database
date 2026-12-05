"""Minimal Flask app that owns the database layer (models + migrations + seed).

The full application lives in voice-emotion-complaints-fullstack; this package
contains only what is needed to create, migrate, seed and query the database.
"""
import os

import click
from dotenv import load_dotenv
from flask import Flask

from app.extensions import db, migrate

load_dotenv()


def create_app(database_url: str | None = None) -> Flask:
    app = Flask(__name__)
    app.config["SQLALCHEMY_DATABASE_URI"] = database_url or os.getenv(
        "DATABASE_URL", "postgresql://postgres:postgres@localhost:5432/emotion_complaints")
    app.config["SQLALCHEMY_TRACK_MODIFICATIONS"] = False
    db.init_app(app)
    from app import models  # noqa: F401
    migrate.init_app(app, db, directory=os.path.join(os.path.dirname(app.root_path), "migrations"))

    @app.cli.command("seed-demo")
    @click.option("--students", default=60)
    @click.option("--complaints", default=400)
    def seed_demo(students, complaints):
        """Insert synthetic demo data (fake people, no audio)."""
        from app.seed import seed_demo_data
        click.echo(seed_demo_data(n_students=students, n_complaints=complaints))

    return app
