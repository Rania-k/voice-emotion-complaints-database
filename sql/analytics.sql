-- Analytics queries for Student Affairs. Run:  psql "$DATABASE_URL" -f sql/analytics.sql
-- Each query is labelled; scripts/run_analytics.py runs them one by one.

-- name: emotion_mix_by_department
-- Share of each detected emotion per department (withdrawn complaints excluded).
SELECT dept.dept_name,
       d.primary_emo,
       COUNT(*)                                                         AS complaints,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY dept.dept_name), 1) AS pct_of_dept
FROM complaint c
JOIN detection_results d ON d.detect_id = c.detect_id
JOIN student_profile sp  ON sp.user_id = c.user_id
JOIN department dept     ON dept.dept_id = sp.dept_id
WHERE c.complaint_status <> 'withdrawn'
GROUP BY dept.dept_name, d.primary_emo
ORDER BY dept.dept_name, complaints DESC;

-- name: resolution_time_by_priority
-- Is triage working? High-priority cases should be resolved fastest.
SELECT priority_level,
       COUNT(*)                                                               AS resolved,
       ROUND(AVG(hours_to_resolve)::numeric, 1)                               AS avg_hours,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY hours_to_resolve))::numeric, 1) AS median_hours,
       ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY hours_to_resolve))::numeric, 1) AS p90_hours
FROM v_resolution_times
GROUP BY priority_level
ORDER BY CASE priority_level WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END;

-- name: weekly_trend
-- Weekly complaint volume and share of high-priority complaints.
SELECT DATE_TRUNC('week', c.submit_date)::date                          AS week,
       COUNT(*)                                                         AS complaints,
       COUNT(*) FILTER (WHERE c.priority_level = 'high')                AS high_priority,
       ROUND(100.0 * COUNT(*) FILTER (WHERE c.priority_level = 'high') / COUNT(*), 1) AS high_pct
FROM complaint c
GROUP BY 1
ORDER BY 1;

-- name: open_alert_backlog
-- Unread high-priority alerts and how long the oldest has waited.
SELECT COUNT(*)                                                                    AS active_alerts,
       MIN(a.alert_timestamp)                                                      AS oldest_alert,
       ROUND(EXTRACT(EPOCH FROM (NOW() - MIN(a.alert_timestamp))) / 3600)::int     AS oldest_hours
FROM priority_alert a
WHERE a.alert_status = 'active';

-- name: repeat_high_priority_students
-- Students with 3 or more high-priority complaints in 30 days: candidates for proactive outreach.
SELECT sp.id_number,
       sp.full_name,
       COUNT(*)                     AS high_priority_30d,
       MAX(c.submit_date)::date     AS latest
FROM complaint c
JOIN student_profile sp ON sp.user_id = c.user_id
WHERE c.priority_level = 'high'
  AND c.submit_date >= NOW() - INTERVAL '30 days'
GROUP BY sp.id_number, sp.full_name
HAVING COUNT(*) >= 3
ORDER BY high_priority_30d DESC, latest DESC;

-- name: model_confidence_by_emotion
-- How sure is the model? Low average confidence on a class suggests reviewing those cases manually.
SELECT d.primary_emo,
       COUNT(*)                                                                   AS detections,
       ROUND(AVG((d.detected_emos ->> d.primary_emo)::numeric) * 100, 1)          AS avg_confidence_pct,
       COUNT(*) FILTER (WHERE (d.detected_emos ->> d.primary_emo)::numeric < 0.6) AS low_confidence
FROM detection_results d
GROUP BY d.primary_emo
ORDER BY detections DESC;

-- name: case_audit_trail
-- Every status change, newest first (from case_history).
SELECT h.complaint_id, h.old_value, h.new_value, h.change_timestamp, u.email AS changed_by
FROM case_history h
LEFT JOIN users u ON u.user_id = h.changed_by
ORDER BY h.change_timestamp DESC
LIMIT 20;
