/*
===============================================================================
PROCEDURE: sp_gold_va05_billing_channel(p_scope_start, p_scope_end)
===============================================================================

OBJETIVO
-------------------------------------------------------------------------------
Montar a gold_va05_billing_channel: cada nota de carro da Z17 emitida no
período, com o canal da ordem de venda que a originou.

    gold_zsdbil17_faturamento (data de emissão no período)
        + silver_va05_sales_order_channel (canal por ordem)
        --> gold_va05_billing_channel

Roda no fim da carga da VA05 (app sap-service, ADR-070), com o mesmo
período da execução: a Gold da Z17 já foi atualizada antes no mesmo lote.


LIGAÇÃO
-------------------------------------------------------------------------------
VA05 sales_order_number (7 dígitos) = Z17 sales_order_number sem os zeros à
esquerda (10 dígitos). As tabelas têm collation diferente; a ordem da VA05
vai para uma tabela temporária com a collation da Z17, então a junção usa a
chave primária da temporária e não dá "Illegal mix of collations".

Canal por ordem: o criado_por é do cabeçalho, então todos os itens da ordem
têm o mesmo canal (conferido em 30/11/2026: 0 ordens com dois canais). A
procedure pega o primeiro item da ordem para data/hora/usuário.

Nota sem ordem na VA05 -> order_channel = 'NOT_FOUND'.

Template do CRM (ALTER 08, 01/12/2026): divisão, CNPJs e códigos fiscais vêm
da Gold da Z17; o PPS (msrp_pr00) vem da Silver da Z17, ligada 1:1 pelo
id_bronze (índice idx_sz17_id_bronze).
Código da divisão (ALTER 09, 01/12/2026): g.division da Gold da Z17.


ESTRATÉGIA
-------------------------------------------------------------------------------
Numa transação: apaga da Gold as notas com emissão no período e regrava a
partir da Z17. Grava em etl_execution_log e devolve um resumo para o app.
===============================================================================
*/

DROP PROCEDURE IF EXISTS bp_datalake.sp_gold_va05_billing_channel;

DELIMITER $$

CREATE PROCEDURE bp_datalake.sp_gold_va05_billing_channel(
    IN p_scope_start VARCHAR(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci,
    IN p_scope_end VARCHAR(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci
)
BEGIN

    -- ------------------------------------------------------------------
    -- 1. CONTROLE E MÉTRICAS
    -- ------------------------------------------------------------------
    DECLARE v_started_at DATETIME DEFAULT NOW();
    DECLARE v_finished_at DATETIME;
    DECLARE v_now DATETIME DEFAULT NOW();
    DECLARE v_execution_id BIGINT DEFAULT NULL;

    DECLARE v_error_code INT DEFAULT NULL;
    DECLARE v_error_message TEXT DEFAULT NULL;

    DECLARE v_source_rows INT DEFAULT 0;
    DECLARE v_deleted_rows INT DEFAULT 0;
    DECLARE v_inserted_rows INT DEFAULT 0;
    DECLARE v_not_found_rows INT DEFAULT 0;


    -- ------------------------------------------------------------------
    -- 2. ERRO: ROLLBACK + LOG ERROR + devolve o erro original
    -- ------------------------------------------------------------------
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            v_error_code = MYSQL_ERRNO,
            v_error_message = MESSAGE_TEXT;

        ROLLBACK;
        DROP TEMPORARY TABLE IF EXISTS tmp_va05_order_channel;

        SET v_finished_at = NOW();

        INSERT INTO bp_datalake.etl_execution_log (
            procedure_name, source_table, target_table, execution_status,
            executed_by, started_at, finished_at, source_rows, selected_rows,
            inserted_rows, updated_rows, rejected_rows, error_code,
            error_message, audit_details, execution_duration_seconds
        )
        VALUES (
            'sp_gold_va05_billing_channel',
            'gold_zsdbil17_faturamento',
            'gold_va05_billing_channel',
            'ERROR',
            CURRENT_USER(),
            v_started_at,
            v_finished_at,
            v_source_rows,
            v_source_rows,
            0,
            0,
            0,
            v_error_code,
            v_error_message,
            JSON_OBJECT('scope_start', p_scope_start, 'scope_end', p_scope_end),
            TIMESTAMPDIFF(SECOND, v_started_at, v_finished_at)
        );

        RESIGNAL;
    END;


    -- ------------------------------------------------------------------
    -- 3. PARÂMETROS
    -- ------------------------------------------------------------------
    IF p_scope_start IS NULL OR p_scope_end IS NULL OR p_scope_start > p_scope_end THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Gold VA05 x Z17 bloqueada: periodo da data de emissao invalido.';
    END IF;

    SELECT COUNT(*) INTO v_source_rows
    FROM bp_datalake.gold_zsdbil17_faturamento
    WHERE issuance_date BETWEEN p_scope_start AND p_scope_end;


    -- ------------------------------------------------------------------
    -- 4. CANAL POR ORDEM (só as ordens das notas do período)
    -- ------------------------------------------------------------------
    -- Collation da Z17 na chave: a junção do passo 6 usa a PRIMARY KEY.
    DROP TEMPORARY TABLE IF EXISTS tmp_va05_order_channel;
    CREATE TEMPORARY TABLE tmp_va05_order_channel (
        sales_order_number VARCHAR(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
        order_channel VARCHAR(20) NOT NULL,
        created_by VARCHAR(12) NULL,
        order_date DATE NULL,
        order_time TIME NULL,
        PRIMARY KEY (sales_order_number)
    ) ENGINE = InnoDB;

    INSERT INTO tmp_va05_order_channel
    SELECT ranked.sales_order_number, ranked.order_channel, ranked.created_by,
           ranked.order_date, ranked.order_time
    FROM (
        SELECT
            s.sales_order_number,
            s.order_channel,
            s.created_by,
            s.order_date,
            s.order_time,
            ROW_NUMBER() OVER (
                PARTITION BY s.sales_order_number
                ORDER BY CAST(s.sales_order_item AS UNSIGNED), s.id
            ) AS item_rank
        FROM bp_datalake.silver_va05_sales_order_channel s
        WHERE s.sales_order_number IN (
            SELECT TRIM(LEADING '0' FROM g.sales_order_number) COLLATE utf8mb4_unicode_ci
            FROM bp_datalake.gold_zsdbil17_faturamento g
            WHERE g.issuance_date BETWEEN p_scope_start AND p_scope_end
        )
    ) ranked
    WHERE ranked.item_rank = 1;


    START TRANSACTION;


    -- ------------------------------------------------------------------
    -- 5. APAGA O PERÍODO DA GOLD
    -- ------------------------------------------------------------------
    DELETE FROM bp_datalake.gold_va05_billing_channel
    WHERE issuance_date BETWEEN p_scope_start AND p_scope_end;

    SET v_deleted_rows = ROW_COUNT();


    -- ------------------------------------------------------------------
    -- 6. REGRAVA A PARTIR DA Z17 (só nota com chassi = carro)
    -- ------------------------------------------------------------------
    INSERT INTO bp_datalake.gold_va05_billing_channel (
        chassis_serial_number, invoice_number, invoice_series, issuance_date,
        plant_code, sales_order_number, sales_order_type, division, division_description,
        order_channel, created_by, order_date, order_time, crm_order_no,
        material, model_simplified, sold_to_party_name, store_code,
        store_name_crm, byd_cnpj_number, sold_to_party_cnpj, ship_to_party_cnpj,
        ncm, cfop, iva, dir_fiscal_icms, dir_fiscal_ipi, dir_fiscal_iss,
        dir_fiscal_cofins, dir_fiscal_pis, total_amount, pps_amount,
        gold_loaded_at
    )
    SELECT
        g.chassis_serial_number,
        g.invoice_number,
        g.invoice_series,
        g.issuance_date,
        g.plant_code,
        TRIM(LEADING '0' FROM g.sales_order_number),
        g.sales_order_type,
        g.division,
        g.division_description,
        COALESCE(v.order_channel, 'NOT_FOUND'),
        v.created_by,
        v.order_date,
        v.order_time,
        NULLIF(TRIM(g.order_no), ''),
        g.material,
        g.model_simplified,
        g.sold_to_party_name,
        g.store_code,
        g.store_name_crm,
        g.byd_cnpj_number,
        g.sold_to_party_cnpj,
        g.ship_to_party_cnpj,
        g.ncm,
        g.cfop,
        g.iva,
        g.dir_fiscal_icms,
        g.dir_fiscal_ipi,
        g.dir_fiscal_iss,
        g.dir_fiscal_cofins,
        g.dir_fiscal_pis,
        g.total_amount,
        s.msrp_pr00,
        v_now
    FROM bp_datalake.gold_zsdbil17_faturamento g
    LEFT JOIN tmp_va05_order_channel v
           ON v.sales_order_number = TRIM(LEADING '0' FROM g.sales_order_number)
    -- PPS: mesma linha da Bronze da Z17 (1:1).
    LEFT JOIN bp_datalake.silver_zsdbil17_outbound_movements s
           ON s.id_bronze = g.id_bronze
    WHERE g.issuance_date BETWEEN p_scope_start AND p_scope_end
      AND COALESCE(TRIM(g.chassis_serial_number), '') <> '';

    SET v_inserted_rows = ROW_COUNT();

    COMMIT;

    SELECT COUNT(*) INTO v_not_found_rows
    FROM bp_datalake.gold_va05_billing_channel
    WHERE issuance_date BETWEEN p_scope_start AND p_scope_end
      AND order_channel = 'NOT_FOUND';

    DROP TEMPORARY TABLE IF EXISTS tmp_va05_order_channel;

    SET v_finished_at = NOW();


    -- ------------------------------------------------------------------
    -- 7. LOG DE SUCESSO + RESUMO PARA O APP
    -- ------------------------------------------------------------------
    INSERT INTO bp_datalake.etl_execution_log (
        procedure_name, source_table, target_table, execution_status,
        executed_by, started_at, finished_at, source_rows, selected_rows,
        inserted_rows, updated_rows, rejected_rows, error_code,
        error_message, audit_details, execution_duration_seconds
    )
    VALUES (
        'sp_gold_va05_billing_channel',
        'gold_zsdbil17_faturamento',
        'gold_va05_billing_channel',
        'SUCCESS',
        CURRENT_USER(),
        v_started_at,
        v_finished_at,
        v_source_rows,
        v_source_rows,
        v_inserted_rows,
        0,
        0,
        NULL,
        NULL,
        JSON_OBJECT(
            'scope_start', p_scope_start,
            'scope_end', p_scope_end,
            'deleted_rows', v_deleted_rows,
            'inserted_rows', v_inserted_rows,
            'not_found_rows', v_not_found_rows
        ),
        TIMESTAMPDIFF(SECOND, v_started_at, v_finished_at)
    );

    SET v_execution_id = LAST_INSERT_ID();

    SELECT
        v_execution_id AS execution_id,
        v_source_rows AS z17_rows,
        v_deleted_rows AS deleted_rows,
        v_inserted_rows AS inserted_rows,
        v_not_found_rows AS not_found_rows,
        TIMESTAMPDIFF(SECOND, v_started_at, v_finished_at) AS duration_seconds;

END$$

DELIMITER ;
