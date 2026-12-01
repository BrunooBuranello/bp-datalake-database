-- ============================================================
-- TABELA: stg_fbl1n
-- CAMADA: Staging (snapshot da última execução)
--
-- ORIGEM:
-- FBL1N (empresa BR00, fornecedores de bronze_fornecedores, TODAS as
-- partidas normais + razão especial por DATA DE LANÇAMENTO), layout global
-- /BRUNO_FBL1N (90 colunas, criado pelo Bruno em 01/12/2026), CSV exportado
-- pelo BYD - Sales Demand Center (sap_service/services/workflows/fbl1n.py).
--
-- OBJETIVO:
-- Receber SÓ a foto da última execução. O app faz TRUNCATE + INSERT aqui e
-- em seguida chama sp_stg_reconcile_fbl1n_bronze, que leva a foto para a
-- bronze_fbl1n sem duplicar (ADR-069 do sap_service, desenho da FBL5N).
--
-- REGRAS:
-- - Mesmas 90 colunas do SAP da Bronze, todas TEXT.
-- - NADA é descartado pelo app: as linhas de rodapé (totais do SAP) também
--   entram aqui; a procedure usa o total em moeda interna como controle.
-- - reconciliation_hash é preenchido pela procedure (não pelo app).
--
-- APLICAR ANTES do deploy do app que grava nesta tabela.
-- ============================================================

CREATE TABLE IF NOT EXISTS bp_datalake.stg_fbl1n (

    -- ========================================================
    -- COLUNAS DO SAP (ordem do CSV)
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
    -- AUDITORIA (mesmo significado da Bronze)
    -- ========================================================
    scope_start TEXT NULL,
    scope_end TEXT NULL,
    dt_carga TEXT NULL,
    id_execucao TEXT NULL,
    source_file TEXT NULL,
    usuario TEXT NULL,

    -- ========================================================
    -- CONTROLE
    -- ========================================================
    -- MD5 de empresa + no_documento + exercicio + item. Preenchido pela procedure.
    reconciliation_hash BINARY(16) NULL,

    INDEX idx_stg_fbl1n_hash (reconciliation_hash)

)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_unicode_ci

COMMENT = 'FBL1N (SAP), snapshot da última execução antes da reconciliação';
