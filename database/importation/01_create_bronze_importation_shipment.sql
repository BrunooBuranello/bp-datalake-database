-- ============================================================
-- TABELA: bp_datalake.bronze_importation_shipment
-- CAMADA: Bronze (entrada pela tela do app importation)
--
-- RASCUNHO 04/12/2026 — ainda NÃO aplicado no banco. Validar com
-- a autora do Atlas antes de criar.
--
-- ORIGEM:
-- Tela Importação (SDC). Nasce da cópia única do banco do Atlas
-- (portal de follow-up de importação, FastAPI/SQLite): tabelas
-- shipments + followup_records.data_json (61 chaves, colunas A:BG
-- da antiga planilha de follow-up). Linhas copiadas ficam com
-- entry_source = ATLAS_IMPORT; depois, só a tela cria e altera
-- (entry_source = APP).
-- Não há tabela _legacy: o arquivo atlas.db fica guardado pela
-- área como histórico e o banco guarda só a versão oficial, já
-- limpa (decisão do Bruno, 04/12/2026; mesmo caminho das
-- Pendências BP da Logística).
--
-- OBJETIVO:
-- Uma linha = um processo de importação (NUMBER OF PROCESS), do
-- PR/PO até a entrega na planta. Base das páginas Importação >
-- Dashboard, Embarques e Custos (BUS), Compras (POs) e
-- Planejamento (PRs e POs).
--
-- ESTRATÉGIA:
-- - Estado atual editável. Toda criação e toda alteração gravam
--   no bronze_importation_shipment_audit_history, na mesma
--   transação, com o valor antes e depois de cada campo.
-- - Nada é apagado: processo errado vira is_canceled = 1 (no
--   Atlas, followup_records tinha ON DELETE CASCADE e apagar um
--   embarque apagava o follow-up junto).
-- - row_version: trava otimista (duas pessoas editando o mesmo
--   processo não se sobrescrevem).
-- - Status, semáforo e lead times NÃO são gravados: são
--   calculados a partir das datas por uma regra única em
--   importation/services/ (no Atlas eram colunas da planilha:
--   STATUS, Transit Time, VENCIMENTO FREE TIME, LT DESEMBARAÇO,
--   MÊS, LT EMISSÃO NF, ETA BYD, ENTREGA X NECESSIDADE, OTD,
--   Port/Airport to BYD, LEAD TIME ENTREGA). Só a exceção manual
--   fica em status_override.
-- - Listas fechadas (códigos em inglês, rótulos em português na
--   tela) definidas em importation/services/. A MESMA regra limpa
--   o banco do Atlas na importação e valida a tela.
--
-- DECISÕES:
-- - Datas como DATE (no Atlas: texto, 126 valores em DD/MM/AAAA
--   misturados com AAAA-MM-DD).
-- - UNIQUE em process_number: é a chave do negócio, única nas
--   1.267 linhas do Atlas, e a tela busca o processo por ela.
-- - Colunas do Atlas que NÃO vêm: FOB BRL e Fator (0% preenchidas),
--   MIGO (6%, um único valor — confirmar), as colunas calculadas
--   acima e as tabelas de login, convites, e-mail, robôs e área
--   pessoal (o SDC tem login, grupos e fila próprios).
-- - data_quality_notes: valores que a importação não conseguiu
--   encaixar (ex.: nome de empresa em QTY CONTAINER, texto em
--   DIAS DE FREE TIME). Limpo ao salvar o processo pela tela.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.bronze_importation_shipment (

    id BIGINT NOT NULL AUTO_INCREMENT,

    -- ========================================================
    -- IDENTIFICAÇÃO
    -- ========================================================

    process_number VARCHAR(30) NOT NULL
        COMMENT 'Número do processo de importação (NUMBER OF PROCESS)',
    business_unit VARCHAR(20) NOT NULL DEFAULT 'BUS'
        COMMENT 'BUS ou AFTER_SALES (BU; PÓS VENDAS e AFTER SALES = AFTER_SALES)',
    import_type VARCHAR(20) NULL
        COMMENT 'DIRECT ou COURIER (IMPORT TYPE)',
    category VARCHAR(40) NULL
        COMMENT 'Categoria do material: FRAME, CKD, BATTERY, AXLE, AIR_CONDITIONING, CKD_AXLE, AFTER_SALES, SAFETY_STOCK... (CATEGORIA)',
    bus_model VARCHAR(20) NULL
        COMMENT 'Modelo do ônibus (BUS MODEL), ex.: BC22',
    item_description VARCHAR(255) NULL
        COMMENT 'Item embarcado (ITEM)',
    supplier_name VARCHAR(150) NULL
        COMMENT 'Fornecedor (SUPPLIER)',
    responsible_user VARCHAR(150) NULL
        COMMENT 'Analista de importação responsável (Responsável)',
    priority VARCHAR(20) NULL
        COMMENT 'Prioridade (PRIORITY): lista a definir; hoje 1, 2, 3, Crítico, Urgente',
    osgt_process_number VARCHAR(30) NULL
        COMMENT 'Processo no OSGT (OSGT PROCESS)',
    status_note VARCHAR(255) NULL
        COMMENT 'Observação de status livre (STATUS 2)',

    -- ========================================================
    -- PLANEJAMENTO E COMPRAS
    -- ========================================================

    pr_number VARCHAR(20) NULL
        COMMENT 'Requisição de compra, informada pelo Planejamento (PR NUMBER)',
    need_date DATE NULL
        COMMENT 'Data de necessidade na planta, informada pelo Planejamento (DEADLINE)',
    po_number VARCHAR(255) NULL
        COMMENT 'Pedido(s) de compra, informado(s) por Compras (PO NUMBER); várias POs separadas por vírgula',
    delay_justification VARCHAR(500) NULL
        COMMENT 'Justificativa de atraso (JUSTIFICATIVA DE ATRASO)',

    -- ========================================================
    -- DATAS E VIAGEM
    -- ========================================================

    modal VARCHAR(10) NULL
        COMMENT 'SEA, AIR ou EXPRESS (MODAL)',
    incoterm CHAR(3) NULL
        COMMENT 'EXW, CFR, CIP, DAP, CIF (INCOTERM)',
    etd DATE NULL COMMENT 'Previsão de saída (ETD)',
    atd DATE NULL COMMENT 'Saída real (ATD)',
    eta DATE NULL COMMENT 'Previsão de chegada (ETA)',
    ata DATE NULL COMMENT 'Chegada real (ATA)',
    free_time_days SMALLINT NULL
        COMMENT 'Dias de free time do contêiner (DIAS DE FREE TIME: 21, 18, 0...)',
    container_quantity SMALLINT NULL
        COMMENT 'Quantidade de contêineres (QTY CONTAINER)',

    -- ========================================================
    -- ROTA E PARCEIROS
    -- ========================================================

    vessel_voyage VARCHAR(100) NULL COMMENT 'Navio / viagem (NAVIO / VIAGEM)',
    shipping_line VARCHAR(60) NULL COMMENT 'Armador (ARMADOR)',
    freight_forwarder VARCHAR(100) NULL COMMENT 'Agente de carga (FREIGHT FORWARDER)',
    bl_booking_number VARCHAR(50) NULL COMMENT 'BL ou booking (BL/BOOKING)',
    port_terminal VARCHAR(100) NULL COMMENT 'Terminal portuário (TERMINAL PORTUÁRIO)',
    customs_broker VARCHAR(100) NULL COMMENT 'Despachante (BROKER)',
    inland_carrier VARCHAR(60) NULL COMMENT 'Transporte rodoviário até a planta (INLAND TRANSPORT)',

    -- ========================================================
    -- DESEMBARAÇO
    -- ========================================================

    clearance_instruction_sent_date DATE NULL
        COMMENT 'Envio da instrução de desembaraço (Envio Instrução Desembaraço)',
    transit_regime VARCHAR(40) NULL
        COMMENT 'Trânsito aduaneiro (DTA): DTA_LOGITIME, DTA_SIMPLIFIED, MULTILOG_CORRIDOR ou NONE',
    bonded_warehouse VARCHAR(100) NULL COMMENT 'Recinto alfandegado (RECINTO ALFANDEGADO)',
    customs_benefit VARCHAR(40) NULL COMMENT 'Benefício fiscal (BENEFÍCIO)',
    customs_declaration_number VARCHAR(30) NULL COMMENT 'Número da DI/DUIMP (NÚMERO DA/DI)',
    customs_declaration_date DATE NULL COMMENT 'Registro da DI/DUIMP (DATA REGISTRO DI)',
    customs_channel VARCHAR(10) NULL COMMENT 'Canal: GREEN, YELLOW ou RED (CHANNEL)',
    customs_clearance_date DATE NULL COMMENT 'Desembaraço (DATA DESEMBARAÇO)',

    -- ========================================================
    -- NOTA FISCAL E ENTREGA
    -- ========================================================

    nf_number VARCHAR(20) NULL COMMENT 'NF de entrada (NF)',
    nf_date DATE NULL COMMENT 'Emissão da NF (DATA NF)',
    nf_amount DECIMAL(15, 2) NULL COMMENT 'Valor da NF em R$ (Valor NF)',
    delivery_location VARCHAR(100) NULL COMMENT 'Local de entrega (LOCAL DE ENTREGA)',
    delivery_date DATE NULL COMMENT 'Entrega na planta (ENTREGA)',
    warehouse_receipt_date DATE NULL
        COMMENT 'Recebimento no armazém (warehouse_receipts.data_receb do Atlas)',

    -- ========================================================
    -- COMERCIAL
    -- ========================================================

    commercial_invoice_number VARCHAR(50) NULL COMMENT 'Invoice do fornecedor (INVOICE)',
    commercial_invoice_date DATE NULL COMMENT 'Data da invoice (INVOICE DATE)',
    payment_terms VARCHAR(60) NULL COMMENT 'Condição de pagamento (TERMS OF PAYMENT)',

    -- ========================================================
    -- STATUS (exceções; o status normal é calculado)
    -- ========================================================

    status_override VARCHAR(40) NULL
        COMMENT 'Status manual quando a regra não cobre (ex.: AWAITING_RFB_ANALYSIS); NULL = calculado',
    is_canceled TINYINT(1) NOT NULL DEFAULT 0
        COMMENT '1 = processo cancelado (STATUS CANCELADO no Atlas)',

    -- ========================================================
    -- QUALIDADE E ORIGEM
    -- ========================================================

    data_quality_notes VARCHAR(1000) NULL
        COMMENT 'Problemas da importação a conferir; limpo ao salvar pela tela',
    entry_source VARCHAR(20) NOT NULL DEFAULT 'APP'
        COMMENT 'ATLAS_IMPORT (cópia do banco do Atlas) ou APP (tela)',
    atlas_source_row INT NULL
        COMMENT 'followup_records.source_row no Atlas (só ATLAS_IMPORT)',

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
        COMMENT 'Lote da gravação (mesmo valor para processos criados ou importados juntos)',

    -- ========================================================
    -- ÍNDICES
    -- ========================================================

    PRIMARY KEY (id),
    UNIQUE KEY uq_bronze_importation_shipment_process (process_number),
    INDEX idx_bronze_importation_shipment_po (po_number),
    INDEX idx_bronze_importation_shipment_pr (pr_number),
    INDEX idx_bronze_importation_shipment_bu_eta (business_unit, eta),
    INDEX idx_bronze_importation_shipment_delivery (delivery_date)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_0900_ai_ci

COMMENT = 'Processos de importação (estado atual; histórico em _audit_history). Substitui o banco do Atlas';
