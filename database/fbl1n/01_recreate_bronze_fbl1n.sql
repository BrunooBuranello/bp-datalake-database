-- ============================================================
-- TABELA: bronze_fbl1n
-- CAMADA: Bronze (histórico das partidas de fornecedores, sem duplicar)
--
-- MIGRAÇÃO ÚNICA (01/12/2026, ADR-069 do sap_service):
-- A bronze_fbl1n antiga era uma FOTO das partidas em aberto do dia
-- (TRUNCATE + INSERT, layout /AP_REPORT, 41 colunas). O portal de
-- comprovantes precisa das partidas COMPENSADAS (check de baixa e data da
-- compensação), então a tabela passa a guardar todas as partidas, no mesmo
-- desenho da FBL5N (stage -> procedure, ADR-043).
--
-- ORIGEM:
-- FBL1N (empresa BR00, fornecedores de bronze_fornecedores, TODAS as
-- partidas normais + razão especial por DATA DE LANÇAMENTO), layout global
-- /BRUNO_FBL1N (90 colunas, criado pelo Bruno em 01/12/2026), CSV exportado
-- pelo BYD - Sales Demand Center (sap_service/services/workflows/fbl1n.py).
--
-- O QUE ESTE SCRIPT FAZ (nesta ordem):
--   1. Backup integral da tabela antiga em bronze_fbl1n_bkp_20261201
--      (falha se o backup já existir: nunca sobrescreve).
--   2. DROP da tabela antiga (o layout mudou de 41 para 90 colunas).
--   3. CREATE da tabela nova, com o mesmo nome.
--
-- PRÉ-REQUISITOS:
-- - Orquestrador desligado e nenhuma FBL1N na fila SAP.
-- - Conferir o processlist antes (DROP pede trava de metadados).
-- - Aplicar ANTES de 02 e 03 e antes do deploy do app.
--
-- ROLLBACK:
--   DROP TABLE bp_datalake.bronze_fbl1n;
--   RENAME TABLE bp_datalake.bronze_fbl1n_bkp_20261201
--             TO bp_datalake.bronze_fbl1n;
-- (e voltar o app para o commit anterior ao ADR-069).
-- O backup pode ser apagado depois que a recarga for conferida.
-- ============================================================


-- ------------------------------------------------------------
-- 1. BACKUP
-- ------------------------------------------------------------
CREATE TABLE bp_datalake.bronze_fbl1n_bkp_20261201
    LIKE bp_datalake.bronze_fbl1n;

INSERT INTO bp_datalake.bronze_fbl1n_bkp_20261201
SELECT * FROM bp_datalake.bronze_fbl1n;


-- ------------------------------------------------------------
-- 2. TABELA ANTIGA FORA
-- ------------------------------------------------------------
DROP TABLE bp_datalake.bronze_fbl1n;


-- ------------------------------------------------------------
-- 3. TABELA NOVA
-- ------------------------------------------------------------
CREATE TABLE bp_datalake.bronze_fbl1n (

    id BIGINT NOT NULL AUTO_INCREMENT,

    -- ========================================================
    -- COLUNAS DO SAP (ordem do CSV, layout /BRUNO_FBL1N)
    -- Bronze fiel à origem: tudo TEXT, tipagem fica para a Silver.
    -- Nomes = cabeçalho do SAP normalizado (cabeçalho repetido ganha
    -- sufixo: item_1, item_2, atribuicao_1). Atenção: "data_de_pagamento"
    -- do SAP é o VENCIMENTO; a baixa é data_de_compensacao + doc_compensacao.
    -- ========================================================
    empresa TEXT NULL,
    fornecedor TEXT NULL,
    nome TEXT NULL,
    tipo_de_documento TEXT NULL,
    referencia TEXT NULL,
    texto TEXT NULL,
    atribuicao TEXT NULL,
    montante_em_moeda_interna TEXT NULL,
    no_documento TEXT NULL,
    data_de_entrada TEXT NULL,
    data_de_compensacao TEXT NULL,
    doc_compensacao TEXT NULL,
    data_do_documento TEXT NULL,
    data_de_lancamento TEXT NULL,
    vencimento_liquido TEXT NULL,
    data_de_pagamento TEXT NULL,
    atraso_apos_vencimento_liquido TEXT NULL,
    bloq_advert TEXT NULL,
    moeda_razao TEXT NULL,
    frmpgto TEXT NULL,
    texto_cab_documento TEXT NULL,
    nome_do_usuario TEXT NULL,
    dias_1 TEXT NULL,
    condicoes_pgto TEXT NULL,
    bloqueio_pgto TEXT NULL,
    dt_base_prazo_pgto TEXT NULL,
    desconto_1 TEXT NULL,
    cod_debito_credito TEXT NULL,
    centro_custo TEXT NULL,
    centro_de_lucro TEXT NULL,
    conta_do_razao TEXT NULL,
    codigo_de_imposto TEXT NULL,
    mont_base_desconto TEXT NULL,
    mont_moeda_doc TEXT NULL,
    montante_irf TEXT NULL,
    documento_de_compras TEXT NULL,
    conta_lncto_contrap TEXT NULL,
    codigo_de_transacao TEXT NULL,
    estorno_com TEXT NULL,
    status TEXT NULL,
    status_do_documento TEXT NULL,
    chave_referencia_3 TEXT NULL,
    chave_referencia_1 TEXT NULL,
    chave_referencia_2 TEXT NULL,
    ordem TEXT NULL,
    chave_de_lancamento TEXT NULL,
    loc_negocios TEXT NULL,
    item TEXT NULL,
    id_linha_lcto TEXT NULL,
    item_1 TEXT NULL,
    no_div_remessa TEXT NULL,
    conta_da_filial TEXT NULL,
    exercicio TEXT NULL,
    divisao TEXT NULL,
    ano_mes TEXT NULL,
    ref_pagamento TEXT NULL,
    tipo_de_conta TEXT NULL,
    conta TEXT NULL,
    periodo_contabil TEXT NULL,
    item_2 TEXT NULL,
    responsavel TEXT NULL,
    ordem_de_pagamento TEXT NULL,
    referencia_a_fatura TEXT NULL,
    chave_de_ordenacao TEXT NULL,
    cod_razao_especial TEXT NULL,
    solicitacao_de_l_c TEXT NULL,
    chave_do_banco TEXT NULL,
    conta_bancaria TEXT NULL,
    hora_do_registro TEXT NULL,
    banco_da_empresa TEXT NULL,
    id_conta TEXT NULL,
    cliente TEXT NULL,
    material TEXT NULL,
    quantidade TEXT NULL,
    montante_pagamento TEXT NULL,
    documento_de_vendas TEXT NULL,
    prazo_validade_l_c TEXT NULL,
    doc_faturamento TEXT NULL,
    tipo_de_movimento TEXT NULL,
    ataso_p_cond_desconto_1 TEXT NULL,
    moeda_do_documento TEXT NULL,
    centro TEXT NULL,
    montante_pago_em_moeda_doc TEXT NULL,
    montante_do_desconto TEXT NULL,
    utilizacao_de_l_c TEXT NULL,
    venc_liquido TEXT NULL,
    fatura_reclamada TEXT NULL,
    item_de_compensacao TEXT NULL,
    referencia_mandato TEXT NULL,
    atribuicao_1 TEXT NULL,

    -- ========================================================
    -- AUDITORIA
    -- ========================================================
    -- Período de lançamento pedido ao SAP na execução que trouxe a linha.
    scope_start TEXT NULL,
    scope_end TEXT NULL,
    dt_carga TEXT NULL,
    id_execucao TEXT NULL,
    source_file TEXT NULL,
    usuario TEXT NULL,

    -- ========================================================
    -- CONTROLE (padrão FBL5N / Z17 / ZFIGLM_48B)
    -- ========================================================

    -- MD5 de empresa + no_documento + exercicio + item: identifica a
    -- PARTIDA (uma linha). Único na tabela (0 repetidas em 14.154 partidas
    -- de 01/11 a 01/12/2026).
    reconciliation_hash BINARY(16) NOT NULL,

    -- ACTIVE  = presente no último snapshot que cobriu a data de lançamento.
    -- MISSING = sumiu de um snapshot que cobria a data (ex.: estorno que
    --           apagou a partida, fornecedor tirado de bronze_fornecedores).
    --           Nunca é apagada da Bronze.
    source_status VARCHAR(10) NOT NULL,

    first_seen_at DATETIME NOT NULL,
    last_seen_at DATETIME NOT NULL,
    missing_since DATETIME NULL,

    PRIMARY KEY (id),

    -- Uma linha por partida: protege contra duplicar mesmo se a procedure
    -- tiver erro.
    UNIQUE KEY uk_bronze_fbl1n_hash (reconciliation_hash),

    -- Consultas mais comuns (portal de comprovantes, Consulta de Dados).
    INDEX idx_bronze_fbl1n_no_documento (no_documento(20)),
    INDEX idx_bronze_fbl1n_fornecedor (fornecedor(20)),
    INDEX idx_bronze_fbl1n_data_de_lancamento (data_de_lancamento(10)),
    INDEX idx_bronze_fbl1n_data_de_compensacao (data_de_compensacao(10)),
    INDEX idx_bronze_fbl1n_doc_compensacao (doc_compensacao(20)),
    INDEX idx_bronze_fbl1n_referencia (referencia(30)),
    INDEX idx_bronze_fbl1n_source_status (source_status),
    INDEX idx_bronze_fbl1n_id_execucao (id_execucao(36))

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_unicode_ci

COMMENT = 'FBL1N partidas de fornecedores (SAP, BR00), histórico reconciliado por partida';
