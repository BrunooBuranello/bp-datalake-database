-- ============================================================
-- TABELA: bp_datalake.bronze_importation_shipment_audit_history
-- CAMADA: Bronze (auditoria)
--
-- RASCUNHO 04/12/2026 — ainda NÃO aplicado no banco.
--
-- ORIGEM:
-- App importation (telas de Importação e carga única do Atlas), na
-- mesma transação de cada gravação em bronze_importation_shipment.
--
-- OBJETIVO:
-- Responder "quem criou ou mudou o quê, quando, de qual valor para
-- qual" em cada processo. Padrão _audit_history do projeto. Também
-- alimenta o card "Últimas movimentações" do Dashboard.
--
-- ESTRATÉGIA:
-- Append-only.
-- - IMPORT: uma linha por processo copiado do Atlas (field_name NULL);
-- - CREATE: uma linha por processo criado na tela (field_name NULL);
-- - UPDATE: uma linha POR CAMPO alterado, com old_value e new_value
--   como texto (datas em AAAA-MM-DD, códigos das listas);
-- - RETURN_TO_PLANNING / RETURN_TO_PURCHASING: devolução da PR ou
--   da PO entre as áreas, com o motivo em reason;
-- - CANCEL: processo cancelado, com o motivo em reason.
-- request_id agrupa as linhas de uma mesma gravação.
--
-- DECISÕES:
-- - O audit_events do Atlas (21 mil eventos desde 07/10/2026, a
--   maioria de robôs e sincronização com a planilha) NÃO é copiado:
--   ele registra o evento, mas não o valor antes e depois. Fica no
--   arquivo atlas.db guardado pela área.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.bronze_importation_shipment_audit_history (

    id BIGINT NOT NULL AUTO_INCREMENT,

    shipment_id BIGINT NOT NULL
        COMMENT 'id em bronze_importation_shipment',
    process_number VARCHAR(30) NOT NULL,

    -- ========================================================
    -- AÇÃO
    -- ========================================================

    action_type VARCHAR(30) NOT NULL
        COMMENT 'IMPORT, CREATE, UPDATE, RETURN_TO_PLANNING, RETURN_TO_PURCHASING ou CANCEL',
    field_name VARCHAR(64) NULL
        COMMENT 'Coluna alterada (só UPDATE)',
    old_value VARCHAR(2000) NULL,
    new_value VARCHAR(2000) NULL,
    reason VARCHAR(500) NULL
        COMMENT 'Motivo (obrigatório em devoluções e cancelamento)',
    changed_by VARCHAR(150) NOT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    request_id CHAR(32) NOT NULL,

    PRIMARY KEY (id),
    INDEX idx_bronze_importation_audit_shipment (shipment_id),
    INDEX idx_bronze_importation_audit_process (process_number),
    INDEX idx_bronze_importation_audit_changed (changed_at)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_0900_ai_ci

COMMENT = 'Quem criou ou alterou cada processo de importação, quando e de qual valor para qual';
