-- The API now writes a player's totals itself when a session ends (recomputed from their ended
-- sessions, so idempotent). The old trigger added the same game a second time, doubling lifetime
-- score, games played and question counts. Remove it.
--
-- Stats already inflated are corrected automatically: they are rewritten from the player's ended
-- sessions the next time that player finishes a game.
BEGIN;
DROP TRIGGER IF EXISTS ofta_trigger_update_user_stats ON ofta_prod.ofta_game_session;
DROP FUNCTION IF EXISTS ofta_prod.ofta_update_user_stats_after_game();
COMMIT;
