-- ============================================================
-- TABELA: bp_datalake.bronze_logistics_bp_pending_audit_history
-- CAMADA: Bronze (auditoria)
--
-- ORIGEM:
-- App logistics (tela Pendências BP e importação da planilha), na
-- mesma transação de cada gravação em bronze_logistics_bp_pending.
--
-- OBJETIVO:
-- Responder "quem criou ou mudou o quê, quando, de qual valor para
-- qual" em cada pendência. Padrão _audit_history do projeto.
--
-- ESTRATÉGIA:
-- Append-only.
-- - IMPORT: uma linha por pendência copiada da planilha
--   (field_name NULL);
-- - CREATE: uma linha por pendência criada na tela (field_name NULL);
-- - UPDATE: uma linha POR CAMPO alterado, com old_value e new_value
--   como texto (datas em AAAA-MM-DD, códigos das listas).
-- request_id agrupa as linhas de uma mesma gravação.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.bronze_logistics_bp_pending_audit_history (

    id BIGINT NOT NULL AUTO_INCREMENT,

    pending_id BIGINT NOT NULL
        COMMENT 'id em bronze_logistics_bp_pending',
    chassis_serial_number VARCHAR(17) NOT NULL,

    -- ========================================================
    -- AÇÃO
    -- ========================================================

    action_type VARCHAR(20) NOT NULL
        COMMENT 'IMPORT, CREATE ou UPDATE',
    field_name VARCHAR(64) NULL
        COMMENT 'Coluna alterada (só UPDATE)',
    old_value VARCHAR(2000) NULL,
    new_value VARCHAR(2000) NULL,
    changed_by VARCHAR(150) NOT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    request_id CHAR(32) NOT NULL,

    PRIMARY KEY (id),
    INDEX idx_bronze_logistics_bp_pending_audit_pending (pending_id),
    INDEX idx_bronze_logistics_bp_pending_audit_chassis (chassis_serial_number),
    INDEX idx_bronze_logistics_bp_pending_audit_changed (changed_at)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_0900_ai_ci

COMMENT = 'Quem criou ou alterou cada Pendência BP, quando e de qual valor para qual';
