-- ============================================================
-- ALTER: gold_va05_billing_channel — código da divisão
--
-- OBJETIVO:
-- Pedido do Bruno em 01/12/2026: o template "Pedidos offline template" da
-- tela Faturamento Offline mostra o código da divisão (00, B1, B2...) ao
-- lado da descrição que já existe (division_description, ALTER 08).
--
-- ORIGEM: gold_zsdbil17_faturamento.division, preenchida pela
-- sp_gold_va05_billing_channel (procedure 07).
--
-- Só ADD COLUMN numa tabela deste domínio. Depois de aplicar, recarregar
-- com a procedure 07 nova:
--   CALL bp_datalake.sp_gold_va05_billing_channel('2026-01-01', '<hoje>');
--
-- ROLLBACK:
--   ALTER TABLE bp_datalake.gold_va05_billing_channel DROP COLUMN division;
-- ============================================================

ALTER TABLE bp_datalake.gold_va05_billing_channel
    ADD COLUMN division VARCHAR(10) NULL AFTER sales_order_type;
