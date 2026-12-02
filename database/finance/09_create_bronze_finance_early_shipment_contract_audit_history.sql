-- ============================================================
-- TABELA: bp_datalake.bronze_finance_early_shipment_contract_audit_history
-- CAMADA: Bronze (auditoria)
--
-- ORIGEM:
-- App finance (tela Embarque Antecipado e importação da planilha),
-- na mesma transação de cada gravação em
-- bronze_finance_early_shipment_contract.
--
-- OBJETIVO:
-- Responder "quem criou ou mudou o quê, quando, de qual valor para
-- qual" em cada loja. Padrão _audit_history do projeto.
--
-- ESTRATÉGIA:
-- Append-only.
-- - IMPORT: uma linha por loja copiada da planilha (field_name NULL,
--   new_value = "linha N");
-- - CREATE: uma linha por loja criada na tela (field_name NULL);
-- - UPDATE: uma linha POR CAMPO alterado, com old_value e new_value
--   como texto (datas em AAAA-MM-DD, códigos das listas).
-- request_id agrupa as linhas de uma mesma gravação.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.bronze_finance_early_shipment_contract_audit_history (

    id BIGINT NOT NULL AUTO_INCREMENT,

    contract_id BIGINT NOT NULL
        COMMENT 'id em bronze_finance_early_shipment_contract',
    store_name VARCHAR(150) NOT NULL
        COMMENT 'Nome da loja no momento da gravação (facilita a leitura do histórico)',

    -- ========================================================
    -- AÇÃO
    -- ========================================================

    action_type VARCHAR(20) NOT NULL
        COMMENT 'IMPORT, CREATE ou UPDATE',
    field_name VARCHAR(64) NULL
        COMMENT 'Coluna alterada (só UPDATE)',
    old_value VARCHAR(1000) NULL,
    new_value VARCHAR(1000) NULL,
    changed_by VARCHAR(150) NOT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    request_id CHAR(32) NOT NULL,

    PRIMARY KEY (id),
    INDEX idx_bronze_finance_early_shipment_audit_contract (contract_id),
    INDEX idx_bronze_finance_early_shipment_audit_changed (changed_at)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_0900_ai_ci

COMMENT = 'Quem criou ou alterou cada contrato de Embarque Antecipado, quando e de qual valor para qual';
