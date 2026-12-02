-- ============================================================
-- TABELA: gold_va05_billing_channel
-- CAMADA: Gold (pronta para a tela e para o template do CRM)
--
-- ORIGEM:
-- bp_datalake.gold_zsdbil17_faturamento (notas de carro da Z17, todas com
-- chassi) + bp_datalake.silver_va05_sales_order_channel (canal da ordem),
-- recalculada pela sp_gold_va05_billing_channel para o período de emissão.
--
-- OBJETIVO:
-- Dizer, por nota fiscal de carro faturada, se a ordem de venda nasceu
-- online (CRM) ou offline (criada à mão no SAP). Pedido do Leonardo (CRM)
-- em 27/11/2026; tela e template para o time do CRM (China) em 01/12/2026.
--
-- LIGAÇÃO (medida em 30/11/2026: 225.461 de 225.461 notas de 2026):
--   VA05 sales_order_number (7 dígitos)
--     = Z17 sales_order_number sem os zeros à esquerda (10 dígitos)
-- As duas tabelas têm collation diferente (Z17 utf8mb4_0900_ai_ci, VA05
-- utf8mb4_unicode_ci): a procedure converte numa tabela temporária.
--
-- ESTRATÉGIA:
-- - Grão: uma nota de carro = chassi + NF + data de emissão + planta
--   (mesma chave da Z17). UNIQUE nessa chave.
-- - Só carro: a Gold da Z17 já é uma linha por chassi faturado; nota sem
--   chassi não entra (pedido do Bruno: "mostrar somente carros").
-- - Nota sem ordem na VA05 entra com order_channel = 'NOT_FOUND' (visível,
--   em vez de sumir ou virar offline por engano).
-- - Carga por período de emissão: DELETE + INSERT numa transação.
--
-- ROLLBACK:
--   DROP TABLE bp_datalake.gold_va05_billing_channel;
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.gold_va05_billing_channel (

    id BIGINT NOT NULL AUTO_INCREMENT,

    -- ========================================================
    -- NOTA FISCAL (chave da Z17)
    -- ========================================================
    chassis_serial_number VARCHAR(17) NOT NULL,
    invoice_number VARCHAR(9) NOT NULL,
    invoice_series VARCHAR(8) NULL,
    issuance_date DATE NOT NULL,
    plant_code VARCHAR(10) NOT NULL,

    -- ========================================================
    -- ORDEM DE VENDA E CANAL
    -- ========================================================
    sales_order_number VARCHAR(10) NOT NULL,          -- número da OV sem zeros (igual à VA05)
    sales_order_type VARCHAR(6) NULL,
    order_channel VARCHAR(20) NOT NULL,               -- ONLINE_CRM | OTHER_INTERFACE | OFFLINE_MANUAL | UNKNOWN | NOT_FOUND
    created_by VARCHAR(12) NULL,                      -- usuário SAP que criou a OV
    order_date DATE NULL,
    order_time TIME NULL,
    crm_order_no VARCHAR(100) NULL,                   -- order_no da Z17 (pedido no CRM)

    -- ========================================================
    -- CARRO, CLIENTE E VALOR (da Z17)
    -- ========================================================
    material VARCHAR(12) NULL,
    model_simplified VARCHAR(100) NULL,
    sold_to_party_name VARCHAR(100) NULL,
    store_code VARCHAR(20) NULL,
    store_name_crm VARCHAR(100) NULL,
    total_amount DECIMAL(15, 2) NULL,

    gold_loaded_at DATETIME NOT NULL,

    PRIMARY KEY (id),

    UNIQUE KEY uk_gold_va05_billing_invoice (chassis_serial_number, invoice_number, issuance_date, plant_code),

    INDEX idx_gold_va05_billing_issuance_date (issuance_date),
    INDEX idx_gold_va05_billing_channel (order_channel, issuance_date),
    INDEX idx_gold_va05_billing_sales_order (sales_order_number),
    INDEX idx_gold_va05_billing_created_by (created_by)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_unicode_ci

COMMENT = 'Notas de carro da Z17 com o canal da ordem de venda (CRM online, outra interface ou manual offline)';
