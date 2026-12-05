-- Reporting views used by the Student Affairs dashboard and the analytics queries.
-- Apply after the schema:  psql "$DATABASE_URL" -f sql/views.sql

-- 1. Open work, most urgent first: what Student Affairs should pick up next.
CREATE OR REPLACE VIEW v_triage_queue AS
SELECT c.complaint_id,
       c.priority_level,
       c.complaint_status,
       d.primary_emo,
       ROUND((d.detected_emos ->> d.primary_emo)::numeric * 100, 1)       AS model_confidence_pct,
       sp.full_name,
       dept.dept_name,
       c.submit_date,
       ROUND(EXTRACT(EPOCH FROM (NOW() - c.submit_date)) / 3600)::int     AS hours_waiting
FROM complaint c
JOIN detection_results d ON d.detect_id = c.detect_id
JOIN student_profile sp  ON sp.user_id = c.user_id
JOIN department dept     ON dept.dept_id = sp.dept_id
WHERE c.complaint_status IN ('open', 'in_progress')
ORDER BY CASE c.priority_level WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END,
         c.submit_date;

-- 2. One row per resolved complaint with its resolution time.
CREATE OR REPLACE VIEW v_resolution_times AS
SELECT c.complaint_id,
       c.priority_level,
       d.primary_emo,
       c.submit_date,
       c.resolved_at,
       EXTRACT(EPOCH FROM (c.resolved_at - c.submit_date)) / 3600.0 AS hours_to_resolve
FROM complaint c
JOIN detection_results d ON d.detect_id = c.detect_id
WHERE c.complaint_status = 'resolved' AND c.resolved_at IS NOT NULL;
