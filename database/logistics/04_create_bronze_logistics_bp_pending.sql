-- ============================================================
-- TABELA: bp_datalake.bronze_logistics_bp_pending
-- CAMADA: Bronze (entrada manual pela tela do app logistics)
--
-- ORIGEM:
-- Tela Logística > Pendências BP. Nasceu da cópia única da
-- planilha "Pendências BP" em 02/12/2026 (entry_source =
-- SHEET_IMPORT, source_row = linha na planilha) e, depois, só a
-- tela cria e altera pendências (entry_source = APP).
-- Não há tabela _legacy: a planilha continua como arquivo
-- histórico da Logística e o banco guarda só a versão oficial,
-- já limpa (decisão do Bruno, 02/12/2026).
--
-- OBJETIVO:
-- Uma linha = uma pendência de um chassi com o BP: substituição
-- (troca de veículo por avaria, incêndio, tombamento...) ou
-- refaturamento. A Logística acompanha a pendência até ela ser
-- finalizada, cancelada ou o veículo ser emplacado.
--
-- ESTRATÉGIA:
-- - Estado atual editável (a pendência evolui), diferente dos
--   embarques (append-only). Toda criação e toda alteração gravam
--   no bronze_logistics_bp_pending_audit_history, na mesma
--   transação, com o valor antes e depois de cada campo.
-- - Nada é apagado: pendência errada vira CANCELED.
-- - row_version: trava otimista. A tela grava só se a versão não
--   mudou desde que a pessoa abriu o formulário (duas pessoas
--   editando a mesma pendência não se sobrescrevem).
-- - Listas fechadas (códigos em inglês, rótulos em português na
--   tela) definidas em logistics/services/bp_pending_rules.py. A
--   MESMA regra limpa a planilha na importação e valida a tela.
-- - Chave da NF (chassi + NF + emissão + planta, regra do
--   projeto): OBRIGATÓRIA nas pendências criadas pela tela
--   (entry_source = APP). O usuário informa chassi, NF e data e a
--   planta vem da Silver da Z17, como no cancelamento manual. As
--   linhas copiadas da planilha ficam sem chave (a planilha não
--   tinha NF; nada é preenchido automaticamente nelas).
-- - Dados do CRM (pedido, status, tipo de venda, loja) e chave de
--   acesso: digitados pela Logística, como na planilha. Consulta
--   automática ao CRM fica para depois (ADR-008 do app).
-- - Emplacamento: preenchido SÓ pela procedure
--   sp_sync_bronze_logistics_bp_pending_licensing (DDL 06), lendo
--   bydmaindb_analytics.daily_report_licensing (só leitura). A tela
--   não edita essas colunas e elas não mudam a situação.
--
-- DECISÕES:
-- - Tipos corretos (DATE, VARCHAR) e não TEXT: a tela valida antes
--   de gravar (mesma exceção do bronze_logistics_shipment).
-- - Sem UNIQUE por chassi: o mesmo chassi pode ter mais de uma
--   pendência ao longo do tempo. O app só barra uma 2ª pendência
--   PENDING do mesmo chassi.
-- - data_quality_notes: problemas que a importação não conseguiu
--   corrigir sozinha (ex.: chassi substituto inválido). A tela
--   mostra essas linhas num filtro próprio; ao salvar a pendência
--   pela tela, as regras já foram aplicadas e o aviso é limpo.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.bronze_logistics_bp_pending (

    id BIGINT NOT NULL AUTO_INCREMENT,

    -- ========================================================
    -- CHASSI E SITUAÇÃO
    -- ========================================================

    chassis_serial_number VARCHAR(17) NOT NULL
        COMMENT 'Chassi com pendência (VIN NUMBER da planilha)',
    invoice_number VARCHAR(9) NULL
        COMMENT 'NF com 9 dígitos; obrigatória em APP (NULL só em SHEET_IMPORT)',
    issuance_date DATE NULL
        COMMENT 'Emissão da NF; obrigatória em APP',
    plant_code VARCHAR(10) NULL
        COMMENT 'Planta da NF (vem da Silver da Z17); obrigatória em APP',
    case_status VARCHAR(20) NOT NULL
        COMMENT 'PENDING, FINISHED, CANCELED ou PLATED (STATUS da planilha; EMPLACADO = PLATED)',
    bp_status VARCHAR(40) NULL
        COMMENT 'Sub-status do BP: AWAITING_DEALER_REFUSAL ou CHASSIS_REPAIRED (Status BP da planilha)',
    pending_reason VARCHAR(20) NOT NULL
        COMMENT 'REPLACEMENT (substituição) ou REINVOICING (refaturamento)',
    responsible_department VARCHAR(20) NOT NULL DEFAULT 'BP'
        COMMENT 'Área responsável pela pendência (hoje só BP)',
    pic VARCHAR(50) NULL
        COMMENT 'Pessoa responsável (lista fechada do app)',

    -- ========================================================
    -- VEÍCULO E VENDA
    -- ========================================================

    byd_branch_state CHAR(2) NULL
        COMMENT 'Filial BYD emissora: BA, ES, PE ou SC (coluna CNPJ da planilha)',
    sales_modality VARCHAR(30) NULL
        COMMENT 'RESALE, DIRECT_SALE, DIRECT_SALE_TAXI, DIRECT_SALE_PCD ou TEST_DRIVE',
    carrier VARCHAR(30) NULL
        COMMENT 'Transportadora (mesma lista da tela de embarques)',
    vin_location VARCHAR(100) NULL
        COMMENT 'Onde o chassi está (texto livre em maiúsculas)',

    -- ========================================================
    -- DATAS DA PENDÊNCIA
    -- ========================================================

    replacement_request_date DATE NULL
        COMMENT 'Data da solicitação; obrigatória na tela (NULL só em linha importada sem data)',
    vin_blocked_date DATE NULL
        COMMENT 'Data do bloqueio do chassi (BLOCKED VIN da planilha)',
    invoice_cancelled_date DATE NULL
        COMMENT 'Data do cancelamento da NF (CANCELLED INVOICE da planilha)',

    -- ========================================================
    -- SUBSTITUTO E CRM
    -- ========================================================

    replacement_chassis_serial_number VARCHAR(17) NULL
        COMMENT 'Chassi substituto (REPLACEMENT VIN / New VIN da planilha)',
    replacement_without_stock TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '1 = sem estoque para substituir (SEM ESTOQUE na planilha)',
    crm_order_no VARCHAR(50) NULL
        COMMENT 'Pedido no CRM (Order Num), digitado',
    is_offline_order TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '1 = Fat. offline: venda sem pedido no CRM (Order Num = offline)',
    crm_status VARCHAR(60) NULL
        COMMENT 'Status do pedido no CRM (Status CRM), digitado; lista fechada do app',
    crm_sales_type VARCHAR(30) NULL
        COMMENT 'Tipo de venda no CRM (Sales Type): Resales, Direct Sales, Showroom, Test Drive',
    store_name VARCHAR(100) NULL
        COMMENT 'Loja (Loja da planilha), digitada',
    access_key CHAR(44) NULL
        COMMENT 'Chave de acesso da NF-e (44 dígitos), digitada',
    remarks VARCHAR(2000) NULL
        COMMENT 'Observação livre (REMARKS)',

    -- ========================================================
    -- EMPLACAMENTO (só a procedure grava)
    -- ========================================================

    is_plated TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '1 = chassi encontrado na daily_report_licensing',
    licensing_date DATE NULL
        COMMENT 'Data do emplacamento (licensing_date)',
    plate_number VARCHAR(10) NULL
        COMMENT 'Placa',
    licensing_checked_at DATETIME NULL
        COMMENT 'Última conferência da procedure',

    -- ========================================================
    -- QUALIDADE E ORIGEM
    -- ========================================================

    data_quality_notes VARCHAR(1000) NULL
        COMMENT 'Problemas da importação a conferir; limpo ao salvar pela tela',
    entry_source VARCHAR(20) NOT NULL DEFAULT 'APP'
        COMMENT 'SHEET_IMPORT (cópia da planilha) ou APP (tela)',
    source_row INT NULL
        COMMENT 'Linha na planilha Pendências BP, aba SUBSTITUIDOS (só SHEET_IMPORT)',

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
        COMMENT 'Lote da criação (mesmo valor para os chassis criados juntos)',

    -- ========================================================
    -- ÍNDICES
    -- ========================================================

    PRIMARY KEY (id),
    INDEX idx_bronze_logistics_bp_pending_chassis (chassis_serial_number),
    INDEX idx_bronze_logistics_bp_pending_key
        (chassis_serial_number, invoice_number, issuance_date, plant_code),
    INDEX idx_bronze_logistics_bp_pending_status (case_status),
    INDEX idx_bronze_logistics_bp_pending_request_date (replacement_request_date)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_0900_ai_ci

COMMENT = 'Pendências BP da Logística (estado atual; histórico em _audit_history). Substitui a planilha Pendências BP';
