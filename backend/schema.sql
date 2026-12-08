-- ================================================
-- ONE FOR THE AGES - DATABASE SCHEMA
-- PostgreSQL 14+
-- Schema: ofta_prod
-- Tables: ofta_* prefix. Timestamp columns end in _tms.
-- Mirrors the live database; apply with setup_database.py.
-- ================================================

CREATE SCHEMA IF NOT EXISTS ofta_prod;

-- ================================================
-- USER ACCOUNT
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_user_account (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    firebase_uid        VARCHAR(255) UNIQUE,
    display_name        VARCHAR(255),
    email               VARCHAR(320),
    country             VARCHAR(2),
    device_os           VARCHAR(50),
    auth_provider       VARCHAR(50) NOT NULL DEFAULT 'anonymous',
    is_banned           BOOLEAN NOT NULL DEFAULT FALSE,
    created_at_tms      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_active_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at_tms      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_ofta_user_firebase_uid ON ofta_prod.ofta_user_account(firebase_uid);
CREATE INDEX IF NOT EXISTS idx_ofta_user_created ON ofta_prod.ofta_user_account(created_at_tms DESC);

-- ================================================
-- PERSON (the people players are asked about)
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_person (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    full_name           VARCHAR(255) NOT NULL,
    date_of_birth       DATE NOT NULL,
    star_sign           VARCHAR(50) NOT NULL,
    primary_category    VARCHAR(100) NOT NULL,
    secondary_category  VARCHAR(100),
    nationality         VARCHAR(100),
    gender              VARCHAR(50),
    popularity_score    NUMERIC NOT NULL DEFAULT 50.0,
    image_url           TEXT,
    image_license       VARCHAR(100),
    hints_easy          JSONB NOT NULL DEFAULT '[]'::jsonb,
    hints_medium        JSONB NOT NULL DEFAULT '[]'::jsonb,
    hints_hard          JSONB NOT NULL DEFAULT '[]'::jsonb,
    aliases             TEXT[] NOT NULL DEFAULT '{}'::text[],
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at_tms      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at_tms      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    attr_value_1        TEXT[],
    attr_value_2        TEXT[],
    attr_value_3        TEXT[],
    attr_value_4        TEXT[],
    attr_value_5        TEXT[],
    attr_value_6        TEXT[],
    attr_value_7        TEXT[],
    attr_desc_1         VARCHAR(100),
    attr_desc_2         VARCHAR(100),
    attr_desc_3         VARCHAR(100),
    attr_desc_4         VARCHAR(100),
    attr_desc_5         VARCHAR(100),
    attr_desc_6         VARCHAR(100),
    attr_desc_7         VARCHAR(100),
    career_status       VARCHAR(20) NOT NULL DEFAULT 'active',
    data_period         SMALLINT,
    CONSTRAINT ofta_person_career_status_check
        CHECK (career_status IN ('active', 'retired', 'deceased'))
);

CREATE INDEX IF NOT EXISTS idx_ofta_person_active ON ofta_prod.ofta_person(is_active);
CREATE INDEX IF NOT EXISTS idx_ofta_person_category ON ofta_prod.ofta_person(primary_category);
CREATE INDEX IF NOT EXISTS idx_ofta_person_name ON ofta_prod.ofta_person(full_name);
CREATE INDEX IF NOT EXISTS idx_ofta_person_popularity ON ofta_prod.ofta_person(popularity_score DESC);

-- ================================================
-- QUESTION TEMPLATE
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_question_template (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    mode            VARCHAR(50) NOT NULL,
    person_id       UUID REFERENCES ofta_prod.ofta_person(id),
    person_id_a     UUID REFERENCES ofta_prod.ofta_person(id),
    person_id_b     UUID REFERENCES ofta_prod.ofta_person(id),
    difficulty      INTEGER NOT NULL,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_ofta_qt_difficulty CHECK (difficulty BETWEEN 1 AND 5),
    CONSTRAINT chk_ofta_qt_mode CHECK (mode IN
        ('AGE_GUESS', 'WHO_OLDER', 'REVERSE_DOB', 'REVERSE_SIGN', 'DAILY_CHALLENGE')),
    CONSTRAINT chk_ofta_qt_persons CHECK (
        (mode IN ('AGE_GUESS', 'REVERSE_DOB', 'REVERSE_SIGN', 'DAILY_CHALLENGE') AND person_id IS NOT NULL)
        OR (mode = 'WHO_OLDER' AND person_id_a IS NOT NULL AND person_id_b IS NOT NULL)
    )
);

CREATE INDEX IF NOT EXISTS idx_ofta_qt_active ON ofta_prod.ofta_question_template(is_active);
CREATE INDEX IF NOT EXISTS idx_ofta_qt_difficulty ON ofta_prod.ofta_question_template(difficulty);
CREATE INDEX IF NOT EXISTS idx_ofta_qt_mode ON ofta_prod.ofta_question_template(mode);
CREATE INDEX IF NOT EXISTS idx_ofta_qt_person ON ofta_prod.ofta_question_template(person_id);

-- ================================================
-- DAILY PACK
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_daily_pack (
    pack_date       DATE PRIMARY KEY,
    pack_json_url   TEXT NOT NULL,
    pack_hash       VARCHAR(64) NOT NULL,
    question_count  INTEGER NOT NULL,
    created_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_ofta_pack_date ON ofta_prod.ofta_daily_pack(pack_date DESC);

-- ================================================
-- GAME SESSION
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_game_session (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id          UUID NOT NULL REFERENCES ofta_prod.ofta_user_account(id),
    mode             VARCHAR(50) NOT NULL,
    pack_date        DATE,
    started_at_tms   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at_tms     TIMESTAMP,
    total_score      INTEGER NOT NULL DEFAULT 0,
    questions_count  INTEGER NOT NULL DEFAULT 0,
    correct_count    INTEGER NOT NULL DEFAULT 0,
    best_streak      INTEGER NOT NULL DEFAULT 0,
    device_os        VARCHAR(50),
    client_version   VARCHAR(50)
);

CREATE INDEX IF NOT EXISTS idx_ofta_session_date ON ofta_prod.ofta_game_session(started_at_tms DESC);
CREATE INDEX IF NOT EXISTS idx_ofta_session_pack ON ofta_prod.ofta_game_session(pack_date);
CREATE INDEX IF NOT EXISTS idx_ofta_session_user ON ofta_prod.ofta_game_session(user_id);

-- ================================================
-- QUESTION ATTEMPT
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_question_attempt (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    session_id            UUID NOT NULL REFERENCES ofta_prod.ofta_game_session(id) ON DELETE CASCADE,
    question_template_id  UUID NOT NULL REFERENCES ofta_prod.ofta_question_template(id),
    question_index        INTEGER NOT NULL,
    shown_at_tms          TIMESTAMP,
    answered_at_tms       TIMESTAMP,
    response_time_ms      INTEGER,
    user_answer           JSONB NOT NULL,
    is_correct            BOOLEAN NOT NULL,
    error_value           NUMERIC,
    hints_used            INTEGER NOT NULL DEFAULT 0,
    score_awarded         INTEGER NOT NULL DEFAULT 0,
    streak_at_time        INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX IF NOT EXISTS idx_ofta_attempt_question ON ofta_prod.ofta_question_attempt(question_template_id);
CREATE INDEX IF NOT EXISTS idx_ofta_attempt_session ON ofta_prod.ofta_question_attempt(session_id);

-- ================================================
-- LEADERBOARD (daily)
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_leaderboard_daily (
    pack_date         DATE NOT NULL,
    user_id           UUID NOT NULL REFERENCES ofta_prod.ofta_user_account(id),
    score             INTEGER NOT NULL,
    rank              INTEGER,
    submitted_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (pack_date, user_id)
);

CREATE INDEX IF NOT EXISTS idx_ofta_lb_daily_score ON ofta_prod.ofta_leaderboard_daily(pack_date, score DESC);
CREATE INDEX IF NOT EXISTS idx_ofta_lb_daily_user ON ofta_prod.ofta_leaderboard_daily(user_id);

-- ================================================
-- USER STATS
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_user_stats (
    user_id             UUID PRIMARY KEY REFERENCES ofta_prod.ofta_user_account(id),
    lifetime_score      BIGINT NOT NULL DEFAULT 0,
    best_streak         INTEGER NOT NULL DEFAULT 0,
    current_streak      INTEGER NOT NULL DEFAULT 0,
    games_played        INTEGER NOT NULL DEFAULT 0,
    total_correct       INTEGER NOT NULL DEFAULT 0,
    total_questions     INTEGER NOT NULL DEFAULT 0,
    accuracy_pct        NUMERIC NOT NULL DEFAULT 0.0,
    favourite_category  VARCHAR(100),
    daily_challenges    INTEGER NOT NULL DEFAULT 0,
    last_daily_date     DATE,
    updated_at_tms      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_ofta_stats_lifetime ON ofta_prod.ofta_user_stats(lifetime_score DESC);
CREATE INDEX IF NOT EXISTS idx_ofta_stats_streak ON ofta_prod.ofta_user_stats(best_streak DESC);

-- ================================================
-- ACHIEVEMENTS
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_achievement (
    id               VARCHAR(100) PRIMARY KEY,
    title            VARCHAR(255) NOT NULL,
    description      TEXT NOT NULL,
    icon             VARCHAR(50),
    condition_type   VARCHAR(100) NOT NULL,
    condition_value  INTEGER NOT NULL,
    created_at_tms   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS ofta_prod.ofta_user_achievement (
    user_id          UUID NOT NULL REFERENCES ofta_prod.ofta_user_account(id),
    achievement_id   VARCHAR(100) NOT NULL REFERENCES ofta_prod.ofta_achievement(id),
    unlocked_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, achievement_id)
);

CREATE INDEX IF NOT EXISTS idx_ofta_user_ach_user ON ofta_prod.ofta_user_achievement(user_id);

-- ================================================
-- TELEMETRY
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_telemetry_event (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID,
    event_type      VARCHAR(100) NOT NULL,
    event_data      JSONB,
    client_ts_tms   TIMESTAMP,
    server_ts_tms   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    device_os       VARCHAR(50),
    app_version     VARCHAR(50)
);

CREATE INDEX IF NOT EXISTS idx_ofta_telemetry_time ON ofta_prod.ofta_telemetry_event(server_ts_tms DESC);
CREATE INDEX IF NOT EXISTS idx_ofta_telemetry_type ON ofta_prod.ofta_telemetry_event(event_type);
CREATE INDEX IF NOT EXISTS idx_ofta_telemetry_user ON ofta_prod.ofta_telemetry_event(user_id);

-- ================================================
-- APP CONFIG
-- ================================================
CREATE TABLE IF NOT EXISTS ofta_prod.ofta_app_config (
    key             VARCHAR(100) PRIMARY KEY,
    value           JSONB NOT NULL,
    updated_at_tms  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ================================================
-- SEED DATA
-- ================================================
INSERT INTO ofta_prod.ofta_achievement (id, title, description, icon, condition_type, condition_value)
VALUES
    ('first_game', 'Welcome to the Game', 'Complete your first game', 'GAME', 'games_played', 1),
    ('streak_5', 'On Fire', 'Get a streak of 5 correct answers', 'FIRE', 'best_streak', 5),
    ('streak_10', 'Unstoppable', 'Get a streak of 10 correct answers', 'BOLT', 'best_streak', 10),
    ('perfect_daily', 'Perfect Day', 'Score 100% on a daily challenge', 'STAR', 'daily_accuracy', 100),
    ('century_club', 'Century Club', 'Play 100 games', 'TROPHY', 'games_played', 100)
ON CONFLICT (id) DO NOTHING;

INSERT INTO ofta_prod.ofta_app_config (key, value)
VALUES
    ('min_client_version', '{"ios": "1.0.0", "android": "1.0.0"}'::jsonb),
    ('feature_flags', '{"reverse_mode": true, "leaderboard": true, "daily_challenge": true}'::jsonb),
    ('maintenance_mode', 'false'::jsonb)
ON CONFLICT (key) DO NOTHING;

-- ================================================
-- FUNCTIONS AND TRIGGERS
-- ================================================
CREATE OR REPLACE FUNCTION ofta_prod.ofta_calculate_age(dob DATE)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    RETURN EXTRACT(YEAR FROM AGE(CURRENT_DATE, dob))::INTEGER;
END;
$$;

CREATE OR REPLACE FUNCTION ofta_prod.ofta_update_user_stats_after_game()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO ofta_prod.ofta_user_stats (user_id)
    VALUES (NEW.user_id)
    ON CONFLICT (user_id) DO NOTHING;

    UPDATE ofta_prod.ofta_user_stats
    SET
        games_played    = games_played + 1,
        lifetime_score  = lifetime_score + NEW.total_score,
        best_streak     = GREATEST(best_streak, NEW.best_streak),
        total_questions = total_questions + NEW.questions_count,
        total_correct   = total_correct + NEW.correct_count,
        accuracy_pct    = CASE
                            WHEN total_questions + NEW.questions_count > 0
                            THEN ((total_correct + NEW.correct_count)::NUMERIC
                                  / (total_questions + NEW.questions_count)::NUMERIC) * 100
                            ELSE 0
                          END,
        updated_at_tms  = CURRENT_TIMESTAMP
    WHERE user_id = NEW.user_id;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS ofta_trigger_update_user_stats ON ofta_prod.ofta_game_session;
CREATE TRIGGER ofta_trigger_update_user_stats
    AFTER UPDATE OF ended_at_tms ON ofta_prod.ofta_game_session
    FOR EACH ROW
    WHEN (NEW.ended_at_tms IS NOT NULL AND OLD.ended_at_tms IS NULL)
    EXECUTE FUNCTION ofta_prod.ofta_update_user_stats_after_game();

SELECT 'OFTA Database Schema Created Successfully!' AS status;
