-- ============================================================
-- PROCEDURE: bp_datalake.sp_sync_bronze_logistics_bp_pending_licensing
-- CAMADA: Bronze (enriquecimento automático das Pendências BP)
--
-- OBJETIVO:
-- Marcar como emplacado o chassi de cada pendência que aparece na
-- base de emplacamento (Relatório de Emplacamento do Data Query):
-- is_plated = 1, licensing_date e plate_number.
--
-- ORIGEM (somente leitura, outro schema; pedido do Bruno em
-- 02/12/2026): bydmaindb_analytics.daily_report_licensing.
-- Nada é escrito fora do bp_datalake.
--
-- QUANDO RODA:
-- - logo depois de cada criação na tela e da cópia da planilha;
-- - de hora em hora, no job logistics_bp_pending_licensing
--   (data_integrations, SCHEDULED_JOBS).
--
-- REGRAS:
-- - Só olha pendências ainda NÃO emplacadas: emplacamento não
--   "desemplaca". Uma vez marcado, fica (o histórico do Detran não
--   volta atrás).
-- - Não muda a situação da pendência (decisão do Bruno: só marca o
--   emplacamento; quem fecha a pendência é a Logística).
-- - Não mexe em row_version: as colunas de emplacamento não são
--   editadas pela tela, então não conflitam com quem está editando.
-- - Cada chassi marcado ganha uma linha UPDATE na auditoria
--   (field_name is_plated, changed_by = nome da procedure).
-- - Busca pela coluna indexada (idx_drl_chassis) com uma tabela
--   temporária de chassis: medido 0,13 s para 316 chassis. Nunca
--   varrer a daily_report_licensing inteira (18 milhões de linhas).
--
-- SAÍDA: um SELECT com checked_count e plated_count.
-- ============================================================

DROP PROCEDURE IF EXISTS bp_datalake.sp_sync_bronze_logistics_bp_pending_licensing;

DELIMITER $$

CREATE PROCEDURE bp_datalake.sp_sync_bronze_logistics_bp_pending_licensing()
BEGIN
    DECLARE v_request_id CHAR(32) DEFAULT REPLACE(UUID(), '-', '');
    DECLARE v_checked INT DEFAULT 0;
    DECLARE v_plated INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    -- 1. Chassis ainda não emplacados.
    DROP TEMPORARY TABLE IF EXISTS tmp_bpp_chassis;
    CREATE TEMPORARY TABLE tmp_bpp_chassis (
        chassis_serial_number VARCHAR(17) COLLATE utf8mb4_0900_ai_ci NOT NULL PRIMARY KEY
    );
    INSERT INTO tmp_bpp_chassis
    SELECT DISTINCT chassis_serial_number
    FROM bp_datalake.bronze_logistics_bp_pending
    WHERE is_plated = 0;
    SET v_checked = ROW_COUNT();

    -- 2. Emplacamento desses chassis (primeiro registro, pelo índice).
    DROP TEMPORARY TABLE IF EXISTS tmp_bpp_licensing;
    CREATE TEMPORARY TABLE tmp_bpp_licensing (
        chassis_serial_number VARCHAR(17) COLLATE utf8mb4_0900_ai_ci NOT NULL PRIMARY KEY,
        licensing_date DATE NULL,
        plate_number VARCHAR(10) NULL
    );
    INSERT INTO tmp_bpp_licensing
    SELECT
        c.chassis_serial_number,
        DATE(MIN(l.licensing_date)),
        LEFT(MIN(NULLIF(TRIM(l.plate_number), '')), 10)
    FROM tmp_bpp_chassis AS c
    JOIN bydmaindb_analytics.daily_report_licensing AS l
        ON l.chassis_number = c.chassis_serial_number
    GROUP BY c.chassis_serial_number;

    START TRANSACTION;

    -- 3. Auditoria antes do UPDATE (precisa do estado "não emplacado").
    INSERT INTO bp_datalake.bronze_logistics_bp_pending_audit_history (
        pending_id, chassis_serial_number, action_type, field_name,
        old_value, new_value, changed_by, request_id
    )
    SELECT p.id, p.chassis_serial_number, 'UPDATE', 'is_plated', '0', '1',
           'sp_sync_bronze_logistics_bp_pending_licensing', v_request_id
    FROM bp_datalake.bronze_logistics_bp_pending AS p
    JOIN tmp_bpp_licensing AS t ON t.chassis_serial_number = p.chassis_serial_number
    WHERE p.is_plated = 0;

    -- 4. Marca o emplacamento.
    UPDATE bp_datalake.bronze_logistics_bp_pending AS p
    JOIN tmp_bpp_licensing AS t ON t.chassis_serial_number = p.chassis_serial_number
    SET p.is_plated = 1,
        p.licensing_date = t.licensing_date,
        p.plate_number = t.plate_number
    WHERE p.is_plated = 0;
    SET v_plated = ROW_COUNT();

    -- 5. Data da última conferência (todas as não emplacadas conferidas).
    UPDATE bp_datalake.bronze_logistics_bp_pending AS p
    JOIN tmp_bpp_chassis AS c ON c.chassis_serial_number = p.chassis_serial_number
    SET p.licensing_checked_at = NOW();

    COMMIT;

    DROP TEMPORARY TABLE IF EXISTS tmp_bpp_chassis;
    DROP TEMPORARY TABLE IF EXISTS tmp_bpp_licensing;

    SELECT v_checked AS checked_count, v_plated AS plated_count;
END$$

DELIMITER ;
