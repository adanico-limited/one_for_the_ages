-- Merge duplicate people (same name + date of birth) created when the musician seed ran twice.
--
-- Keeps the earliest row of each group, repoints its questions and recorded answers to the keeper,
-- removes the duplicate questions and people, then adds a unique index so it cannot recur.
--
-- Safe by default: the script ends in ROLLBACK and prints before/after counts. Read them, then change
-- the last line to COMMIT and run it again:
--     psql -v ON_ERROR_STOP=1 -f backend/migrations/002_dedupe_persons.sql
BEGIN;

\echo '--- before'
SELECT (SELECT count(*) FROM ofta_prod.ofta_person)             AS people,
       (SELECT count(*) FROM ofta_prod.ofta_question_template)  AS questions,
       (SELECT count(*) FROM ofta_prod.ofta_question_attempt)   AS attempts;

CREATE TEMP TABLE person_map ON COMMIT DROP AS
SELECT id AS loser_id, keeper_id
FROM (
    SELECT id,
           first_value(id) OVER (PARTITION BY lower(full_name), date_of_birth
                                 ORDER BY created_at_tms, id) AS keeper_id
    FROM ofta_prod.ofta_person
) x
WHERE id <> keeper_id;

-- Every question that mentions a duplicate, rewritten to point at the keeper.
CREATE TEMP TABLE tmpl_fix ON COMMIT DROP AS
SELECT t.id,
       t.mode,
       COALESCE(m1.keeper_id, t.person_id)   AS person_id,
       COALESCE(m2.keeper_id, t.person_id_a) AS person_id_a,
       COALESCE(m3.keeper_id, t.person_id_b) AS person_id_b
FROM ofta_prod.ofta_question_template t
LEFT JOIN person_map m1 ON m1.loser_id = t.person_id
LEFT JOIN person_map m2 ON m2.loser_id = t.person_id_a
LEFT JOIN person_map m3 ON m3.loser_id = t.person_id_b
WHERE m1.loser_id IS NOT NULL OR m2.loser_id IS NOT NULL OR m3.loser_id IS NOT NULL;

-- A pair that collapses onto one person is no longer a valid question.
CREATE TEMP TABLE tmpl_invalid ON COMMIT DROP AS
SELECT id FROM tmpl_fix WHERE mode = 'WHO_OLDER' AND person_id_a = person_id_b;

DELETE FROM tmpl_fix WHERE id IN (SELECT id FROM tmpl_invalid);

-- For each rewritten question: the question that already exists for the keeper, or else the first of
-- the rewritten ones (so exactly one survives per mode and people).
CREATE TEMP TABLE tmpl_target ON COMMIT DROP AS
SELECT f.id AS old_id,
       COALESCE(
           (SELECT e.id FROM ofta_prod.ofta_question_template e
             WHERE e.id NOT IN (SELECT id FROM tmpl_fix)
               AND e.id NOT IN (SELECT id FROM tmpl_invalid)
               AND e.mode = f.mode
               AND e.person_id   IS NOT DISTINCT FROM f.person_id
               AND e.person_id_a IS NOT DISTINCT FROM f.person_id_a
               AND e.person_id_b IS NOT DISTINCT FROM f.person_id_b
             ORDER BY e.id LIMIT 1),
           first_value(f.id) OVER (PARTITION BY f.mode, f.person_id, f.person_id_a, f.person_id_b ORDER BY f.id)
       ) AS new_id
FROM tmpl_fix f;

-- 1. recorded answers follow the surviving question
UPDATE ofta_prod.ofta_question_attempt a
SET question_template_id = tt.new_id
FROM tmpl_target tt
WHERE a.question_template_id = tt.old_id AND tt.new_id <> tt.old_id;

-- 2. questions that survive now point at the keepers
UPDATE ofta_prod.ofta_question_template t
SET person_id = f.person_id, person_id_a = f.person_id_a, person_id_b = f.person_id_b,
    updated_at_tms = CURRENT_TIMESTAMP
FROM tmpl_fix f JOIN tmpl_target tt ON tt.old_id = f.id AND tt.new_id = tt.old_id
WHERE t.id = f.id;

-- 3. everything else is a duplicate question (an invalid pair with answers recorded fails here on purpose)
DELETE FROM ofta_prod.ofta_question_template t
USING tmpl_target tt
WHERE t.id = tt.old_id AND tt.new_id <> tt.old_id;

DELETE FROM ofta_prod.ofta_question_template WHERE id IN (SELECT id FROM tmpl_invalid);

-- 4. the duplicate people
DELETE FROM ofta_prod.ofta_person WHERE id IN (SELECT loser_id FROM person_map);

CREATE UNIQUE INDEX IF NOT EXISTS ux_ofta_person_name_dob
    ON ofta_prod.ofta_person (lower(full_name), date_of_birth);

\echo '--- after'
SELECT (SELECT count(*) FROM ofta_prod.ofta_person)             AS people,
       (SELECT count(*) FROM ofta_prod.ofta_question_template)  AS questions,
       (SELECT count(*) FROM ofta_prod.ofta_question_attempt)   AS attempts,
       (SELECT count(*) FROM (SELECT 1 FROM ofta_prod.ofta_person
                              GROUP BY lower(full_name), date_of_birth HAVING count(*) > 1) d) AS duplicate_groups_left,
       (SELECT count(*) FROM (SELECT 1 FROM ofta_prod.ofta_question_template
                              GROUP BY mode, person_id, person_id_a, person_id_b HAVING count(*) > 1) d) AS duplicate_question_groups;

ROLLBACK;  -- change to COMMIT once the counts above look right
