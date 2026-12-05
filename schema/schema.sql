-- Voice-Emotion Complaint System: PostgreSQL schema
-- Generated from the SQLAlchemy models by scripts/export_schema.py. Do not edit by hand.

BEGIN;

CREATE TYPE alert_status_enum AS ENUM ('active', 'read');
CREATE TYPE complaint_status_enum AS ENUM ('open', 'in_progress', 'resolved', 'closed', 'withdrawn');
CREATE TYPE gender_enum AS ENUM ('Male', 'Female', 'Other');
CREATE TYPE priority_level_enum AS ENUM ('low', 'medium', 'high');

CREATE TABLE department (
	dept_id SERIAL NOT NULL,
	dept_name VARCHAR(100) NOT NULL,
	PRIMARY KEY (dept_id),
	UNIQUE (dept_name)
);

CREATE TABLE ml_model (
	model_id SERIAL NOT NULL,
	model_name VARCHAR(100) NOT NULL,
	model_type VARCHAR(50),
	version VARCHAR(20),
	created_at TIMESTAMP WITHOUT TIME ZONE,
	activated_at TIMESTAMP WITHOUT TIME ZONE,
	storage_path VARCHAR(255),
	accuracy FLOAT,
	PRIMARY KEY (model_id)
);

CREATE TABLE users (
	user_id SERIAL NOT NULL,
	password_hash VARCHAR(256) NOT NULL,
	email VARCHAR(120) NOT NULL,
	role VARCHAR(50) NOT NULL,
	reg_date TIMESTAMP WITHOUT TIME ZONE,
	last_login TIMESTAMP WITHOUT TIME ZONE,
	is_active BOOLEAN,
	PRIMARY KEY (user_id),
	CONSTRAINT ck_users_role CHECK (role IN ('student', 'admin'))
);
CREATE UNIQUE INDEX ix_users_email ON users (email);
CREATE INDEX ix_users_last_login ON users (last_login);

CREATE TABLE audio_rec (
	rec_id SERIAL NOT NULL,
	user_id INTEGER NOT NULL,
	processing_status VARCHAR(50),
	upload_time TIMESTAMP WITHOUT TIME ZONE,
	transcription_status VARCHAR(50),
	PRIMARY KEY (rec_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);
CREATE INDEX idx_processing_status ON audio_rec (processing_status);
CREATE INDEX idx_user_uploads ON audio_rec (user_id, upload_time);

CREATE TABLE auth_sessions (
	session_id SERIAL NOT NULL,
	user_id INTEGER NOT NULL,
	token_hash VARCHAR(256) NOT NULL,
	ip_add VARCHAR(50),
	created_at TIMESTAMP WITHOUT TIME ZONE,
	expired_at TIMESTAMP WITHOUT TIME ZONE,
	is_revoked BOOLEAN,
	user_agent VARCHAR(255),
	PRIMARY KEY (session_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE TABLE student_profile (
	profile_id SERIAL NOT NULL,
	user_id INTEGER NOT NULL,
	full_name VARCHAR(100) NOT NULL,
	id_number VARCHAR(50) NOT NULL,
	gender gender_enum,
	academic_year VARCHAR(50),
	dept_id INTEGER NOT NULL,
	phone VARCHAR(20),
	PRIMARY KEY (profile_id),
	CONSTRAINT uq_user_department UNIQUE (user_id, dept_id),
	UNIQUE (user_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id),
	UNIQUE (id_number),
	FOREIGN KEY(dept_id) REFERENCES department (dept_id)
);

CREATE TABLE chat_response (
	response_id SERIAL NOT NULL,
	rec_id INTEGER NOT NULL,
	user_id INTEGER NOT NULL,
	resp_type VARCHAR(50),
	resp_text TEXT,
	resp_timestamp TIMESTAMP WITHOUT TIME ZONE,
	follow_up_req BOOLEAN,
	PRIMARY KEY (response_id),
	FOREIGN KEY(rec_id) REFERENCES audio_rec (rec_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);

CREATE TABLE detection_results (
	detect_id SERIAL NOT NULL,
	rec_id INTEGER NOT NULL,
	user_id INTEGER NOT NULL,
	primary_emo VARCHAR(50),
	detected_emos JSON,
	severity_level VARCHAR(20),
	model_id INTEGER,
	error_message TEXT,
	PRIMARY KEY (detect_id),
	FOREIGN KEY(rec_id) REFERENCES audio_rec (rec_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id),
	FOREIGN KEY(model_id) REFERENCES ml_model (model_id)
);
CREATE INDEX idx_detect_rec ON detection_results (rec_id);
CREATE INDEX idx_detect_user ON detection_results (user_id, detect_id);
CREATE INDEX idx_primary_emo ON detection_results (primary_emo);
CREATE INDEX idx_severity ON detection_results (severity_level);

CREATE TABLE feature_vectors (
	feature_id SERIAL NOT NULL,
	rec_id INTEGER NOT NULL,
	mfcc JSON,
	rmse FLOAT,
	zcr FLOAT,
	PRIMARY KEY (feature_id),
	FOREIGN KEY(rec_id) REFERENCES audio_rec (rec_id)
);
CREATE INDEX ix_feature_vectors_rec_id ON feature_vectors (rec_id);

CREATE TABLE preprocessing_results (
	prepro_id SERIAL NOT NULL,
	rec_id INTEGER NOT NULL,
	noise_red BOOLEAN,
	sampling_rate INTEGER,
	features_extracted BOOLEAN,
	prepro_time FLOAT,
	error_message TEXT,
	PRIMARY KEY (prepro_id),
	FOREIGN KEY(rec_id) REFERENCES audio_rec (rec_id)
);
CREATE INDEX ix_preprocessing_results_rec_id ON preprocessing_results (rec_id);

CREATE TABLE complaint (
	complaint_id SERIAL NOT NULL,
	detect_id INTEGER NOT NULL,
	user_id INTEGER NOT NULL,
	priority_level priority_level_enum,
	submit_date TIMESTAMP WITHOUT TIME ZONE,
	resolved_at TIMESTAMP WITHOUT TIME ZONE,
	complaint_status complaint_status_enum NOT NULL,
	actions TEXT,
	PRIMARY KEY (complaint_id),
	FOREIGN KEY(detect_id) REFERENCES detection_results (detect_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id)
);
CREATE INDEX ix_complaint_detect_id ON complaint (detect_id);
CREATE INDEX ix_complaint_user_id ON complaint (user_id);

CREATE TABLE priority_alert (
	alert_id SERIAL NOT NULL,
	detect_id INTEGER NOT NULL,
	alert_status alert_status_enum,
	alert_timestamp TIMESTAMP WITHOUT TIME ZONE,
	PRIMARY KEY (alert_id),
	FOREIGN KEY(detect_id) REFERENCES detection_results (detect_id)
);
CREATE INDEX idx_alert_status ON priority_alert (alert_status, alert_timestamp);
CREATE INDEX ix_priority_alert_detect_id ON priority_alert (detect_id);

CREATE TABLE case_history (
	history_id SERIAL NOT NULL,
	complaint_id INTEGER NOT NULL,
	changed_by INTEGER,
	field_changed VARCHAR(50),
	old_value TEXT,
	new_value TEXT,
	change_timestamp TIMESTAMP WITHOUT TIME ZONE,
	notes TEXT,
	PRIMARY KEY (history_id),
	FOREIGN KEY(complaint_id) REFERENCES complaint (complaint_id),
	FOREIGN KEY(changed_by) REFERENCES users (user_id)
);
CREATE INDEX ix_case_history_changed_by ON case_history (changed_by);
CREATE INDEX ix_case_history_complaint_id ON case_history (complaint_id);

CREATE TABLE case_report (
	report_id SERIAL NOT NULL,
	complaint_id INTEGER NOT NULL,
	content TEXT,
	generated_at TIMESTAMP WITHOUT TIME ZONE,
	recommendations TEXT,
	pdf_generated BOOLEAN,
	PRIMARY KEY (report_id),
	FOREIGN KEY(complaint_id) REFERENCES complaint (complaint_id)
);
CREATE INDEX ix_case_report_complaint_id ON case_report (complaint_id);

CREATE TABLE notifications (
	notification_id SERIAL NOT NULL,
	user_id INTEGER NOT NULL,
	complaint_id INTEGER,
	sent_at TIMESTAMP WITHOUT TIME ZONE,
	message TEXT NOT NULL,
	read_status BOOLEAN,
	read_at TIMESTAMP WITHOUT TIME ZONE,
	PRIMARY KEY (notification_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id),
	FOREIGN KEY(complaint_id) REFERENCES complaint (complaint_id)
);
CREATE INDEX idx_notification_timeline ON notifications (user_id, sent_at);
CREATE INDEX ix_notifications_complaint_id ON notifications (complaint_id);

CREATE TABLE user_feedback (
	feedback_id SERIAL NOT NULL,
	rec_id INTEGER NOT NULL,
	user_id INTEGER NOT NULL,
	complaint_id INTEGER,
	rating INTEGER,
	comments TEXT,
	feedback_timestamp TIMESTAMP WITHOUT TIME ZONE,
	PRIMARY KEY (feedback_id),
	CONSTRAINT ck_feedback_rating CHECK (rating BETWEEN 1 AND 5),
	FOREIGN KEY(rec_id) REFERENCES audio_rec (rec_id),
	FOREIGN KEY(user_id) REFERENCES users (user_id),
	FOREIGN KEY(complaint_id) REFERENCES complaint (complaint_id)
);
CREATE INDEX idx_feedback_complaint ON user_feedback (complaint_id, rating);

COMMIT;
