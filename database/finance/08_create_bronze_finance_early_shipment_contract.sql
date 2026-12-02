-- ============================================================
-- TABELA: bp_datalake.bronze_finance_early_shipment_contract
-- CAMADA: Bronze (entrada manual pela tela do app finance)
--
-- ORIGEM:
-- Tela Financeiro > Embarque Antecipado. Nasceu da cópia única da
-- planilha "Embarque_Antecipado_Atualizado" do Financeiro em
-- 02/12/2026 (entry_source = SHEET_IMPORT, source_row = linha na
-- planilha) e, depois, só a tela cria e altera lojas
-- (entry_source = APP).
-- Não há tabela _legacy: a planilha continua como arquivo
-- histórico do time e o banco guarda só a versão oficial, já limpa
-- (decisão do Bruno, 02/12/2026).
--
-- OBJETIVO:
-- Uma linha = uma loja (ou pátio) de dealer e a situação do
-- contrato de crédito de Embarque Antecipado dela: assinado ou não
-- assinado e a data da assinatura. Responde "quantas lojas e
-- quantos CNPJs de cada grupo já assinaram, e quais faltam".
--
-- ESTRATÉGIA:
-- - Estado atual editável. Toda criação e toda alteração gravam no
--   bronze_finance_early_shipment_contract_audit_history, na mesma
--   transação, com o valor antes e depois de cada campo.
-- - Nada é apagado pela tela.
-- - row_version: trava otimista. A tela grava só se a versão não
--   mudou desde que a pessoa abriu o formulário (duas pessoas
--   editando a mesma loja não se sobrescrevem).
-- - Regras em finance/services/early_shipment_rules.py: a MESMA
--   regra limpa a planilha na importação e valida a tela.
-- - Na tela, grupo, loja, CNPJ e código SAP são obrigatórios.
--   dealer_group e sap_customer_code aceitam NULL só para linhas
--   importadas que não tinham o dado (ficam com aviso em
--   data_quality_notes até alguém completar pela tela).
--
-- DECISÕES:
-- - Tipos corretos (DATE, VARCHAR) e não TEXT: a tela valida antes
--   de gravar (mesma exceção do bronze_finance_credit_receipt).
-- - UNIQUE em store_name (exceção ao padrão da Bronze): uma loja
--   tem um único contrato de Embarque Antecipado; uma segunda linha
--   com o mesmo nome é sempre duplicidade de digitação, nunca
--   histórico (o histórico fica na _audit_history).
-- - CNPJ SEM UNIQUE: a loja e o pátio dela podem usar o mesmo CNPJ
--   (na planilha de 02/12/2026: 301 lojas, 284 CNPJs).
-- - dealer_group é texto livre por enquanto (pedido do Bruno,
--   02/12/2026); regras de lista virão depois.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.bronze_finance_early_shipment_contract (

    id BIGINT NOT NULL AUTO_INCREMENT,

    -- ========================================================
    -- LOJA
    -- ========================================================

    dealer_group VARCHAR(100) NULL
        COMMENT 'Grupo do dealer (texto livre, maiúsculas). Obrigatório na tela; NULL só em linha importada sem grupo',
    store_name VARCHAR(150) NOT NULL
        COMMENT 'Nome da loja ou pátio (Loja da planilha), maiúsculas',
    legal_name VARCHAR(200) NULL
        COMMENT 'Razão social',
    cnpj CHAR(14) NOT NULL
        COMMENT 'CNPJ só com dígitos (14), dígitos verificadores conferidos na tela',
    sap_customer_code VARCHAR(10) NULL
        COMMENT 'Código do cliente no SAP (só dígitos). Obrigatório na tela; NULL só em linha importada sem código',
    city VARCHAR(100) NULL
        COMMENT 'Cidade da loja',
    state_code CHAR(2) NULL
        COMMENT 'UF da loja (sigla)',

    -- ========================================================
    -- CONTRATO DE EMBARQUE ANTECIPADO
    -- ========================================================

    contract_status VARCHAR(20) NOT NULL
        COMMENT 'SIGNED (assinado) ou NOT_SIGNED (não assinado)',
    signed_date DATE NULL
        COMMENT 'Data da assinatura. Obrigatória para SIGNED na tela; sempre NULL para NOT_SIGNED',

    -- ========================================================
    -- QUALIDADE E ORIGEM
    -- ========================================================

    data_quality_notes VARCHAR(1000) NULL
        COMMENT 'Problemas da importação a conferir; limpo ao salvar pela tela',
    entry_source VARCHAR(20) NOT NULL DEFAULT 'APP'
        COMMENT 'SHEET_IMPORT (cópia da planilha) ou APP (tela)',
    source_row INT NULL
        COMMENT 'Linha na planilha Embarque_Antecipado_Atualizado (só SHEET_IMPORT)',

    -- ========================================================
    -- AUDITORIA
    -- ========================================================

    created_by VARCHAR(150) NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_by VARCHAR(150) NULL,
    updated_at DATETIME NULL,
    row_version INT NOT NULL DEFAULT 1
        COMMENT 'Trava otimista: sobe 1 a cada alteração',
    request_id CHAR(32) NOT NULL
        COMMENT 'Lote da gravação (mesmo valor para as linhas importadas juntas)',

    -- ========================================================
    -- ÍNDICES
    -- ========================================================

    PRIMARY KEY (id),
    UNIQUE KEY uq_bronze_finance_early_shipment_contract_store (store_name),
    INDEX idx_bronze_finance_early_shipment_contract_group (dealer_group),
    INDEX idx_bronze_finance_early_shipment_contract_cnpj (cnpj),
    INDEX idx_bronze_finance_early_shipment_contract_status (contract_status)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_0900_ai_ci

COMMENT = 'Contrato de Embarque Antecipado por loja de dealer (estado atual; histórico em _audit_history). Substitui a planilha Embarque_Antecipado_Atualizado';
