-- ============================================================
-- ALTER: gold_va05_billing_channel — colunas do template do CRM
--
-- OBJETIVO:
-- Pedido do Bruno em 01/12/2026: baixar pela tela Faturamento Offline um
-- template para o time do CRM (China), com divisão, CNPJs, códigos fiscais
-- da Gold da Z17 e o PPS (preço público sugerido).
--
-- ORIGEM DAS COLUNAS (preenchidas pela sp_gold_va05_billing_channel):
--   gold_zsdbil17_faturamento           division_description, CNPJs, ncm,
--                                       cfop, iva, dir_fiscal_*
--   silver_zsdbil17_outbound_movements  msrp_pr00 -> pps_amount
--                                       (ligação 1:1 por id_bronze, medida em
--                                       01/12/2026: 231.606 de 231.606 notas)
--
-- Só ADD COLUMN numa tabela nova deste domínio (nada existente muda).
-- Depois de aplicar, recarregar com a procedure 07 nova.
--
-- ROLLBACK:
--   ALTER TABLE bp_datalake.gold_va05_billing_channel
--       DROP COLUMN division_description, DROP COLUMN byd_cnpj_number,
--       DROP COLUMN sold_to_party_cnpj, DROP COLUMN ship_to_party_cnpj,
--       DROP COLUMN ncm, DROP COLUMN cfop, DROP COLUMN iva,
--       DROP COLUMN dir_fiscal_icms, DROP COLUMN dir_fiscal_ipi,
--       DROP COLUMN dir_fiscal_iss, DROP COLUMN dir_fiscal_cofins,
--       DROP COLUMN dir_fiscal_pis, DROP COLUMN pps_amount;
-- ============================================================

ALTER TABLE bp_datalake.gold_va05_billing_channel
    ADD COLUMN division_description VARCHAR(100) NULL AFTER sales_order_type,
    ADD COLUMN byd_cnpj_number CHAR(14) NULL AFTER store_name_crm,
    ADD COLUMN sold_to_party_cnpj CHAR(14) NULL AFTER byd_cnpj_number,
    ADD COLUMN ship_to_party_cnpj CHAR(14) NULL AFTER sold_to_party_cnpj,
    ADD COLUMN ncm VARCHAR(10) NULL AFTER ship_to_party_cnpj,
    ADD COLUMN cfop VARCHAR(10) NULL AFTER ncm,
    ADD COLUMN iva VARCHAR(20) NULL AFTER cfop,
    ADD COLUMN dir_fiscal_icms VARCHAR(20) NULL AFTER iva,
    ADD COLUMN dir_fiscal_ipi VARCHAR(20) NULL AFTER dir_fiscal_icms,
    ADD COLUMN dir_fiscal_iss VARCHAR(20) NULL AFTER dir_fiscal_ipi,
    ADD COLUMN dir_fiscal_cofins VARCHAR(20) NULL AFTER dir_fiscal_iss,
    ADD COLUMN dir_fiscal_pis VARCHAR(20) NULL AFTER dir_fiscal_cofins,
    ADD COLUMN pps_amount DECIMAL(18, 2) NULL AFTER total_amount;
