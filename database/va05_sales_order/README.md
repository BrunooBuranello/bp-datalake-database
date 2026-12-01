# VA05 — ordens de venda e canal online/offline

Pedido do time CRM (27/11/2026): saber se cada pedido faturado nasceu
**online** (CRM) ou **offline** (criado à mão no SAP por usuário BYD) e
gerar um template para o time do CRM (China) corrigir o CRM.

## Fluxo

```text
SAP VA05 (data do documento, todas as colunas) -> CSV csv-LEAN-STANDARD
   │  app: TRUNCATE + INSERT
   ▼
stg_va05_sales_order                 foto da última execução (97 colunas TEXT)
   │  sp_stg_reconcile_va05_sales_order_bronze(início, fim)
   ▼
bronze_va05_sales_order              histórico sem repetir: 1 linha por item
   │  sp_silver_va05_sales_order_channel(início, fim)
   ▼
silver_va05_sales_order_channel      tipada + order_channel
   │  sp_gold_va05_billing_channel(início, fim)   + gold_zsdbil17_faturamento
   ▼
gold_va05_billing_channel            1 nota de carro da Z17 + canal da ordem
```

## Regras

- **Grão:** item da ordem (`documento_de_vendas` + `item`). Medido em
  27/11/2026: 3.932 itens, 1.808 ordens, 0 repetições.
- **Sem linhas repetidas:** a VA05 roda de hora em hora sobre o mesmo
  período, como a Z17. O `reconciliation_hash` (MD5 de documento + item) é
  `UNIQUE` na Bronze; cada execução substitui o item pelo estado atual e
  preserva `first_seen_at`. Item que some de um período coberto vira
  `MISSING` (nunca é apagado).
- **Canal** (`order_channel`, pelo `criado_por`):

  | `criado_por` | Canal |
  |---|---|
  | `RFC_BRCRM` | `ONLINE_CRM` |
  | outro `RFC_*` (DMS, Mall, BSS) | `OTHER_INTERFACE` |
  | usuário pessoal (`MXSD*`, `HQMM*`...) | `OFFLINE_MANUAL` |
  | vazio | `UNKNOWN` |

- **Ligação com o faturamento:** `sales_order_number` da Silver =
  `sales_order_number` da Z17 **sem os zeros à esquerda** (a Z17 guarda 10
  dígitos). As tabelas têm collation diferente (Z17 `utf8mb4_0900_ai_ci`,
  VA05 `utf8mb4_unicode_ci`); a procedure da Gold converte numa tabela
  temporária. Medido em 30/11/2026: 225.461 de 225.461 notas de 2026.
  `customer_reference` traz o chassi nas ordens de carro.
- **Template do CRM:** a Gold também leva divisão, CNPJs e códigos fiscais
  da Gold da Z17 e o PPS (`msrp_pr00` da Silver da Z17, ligada 1:1 por
  `id_bronze`), para o botão "Baixar template CRM" da tela.
- **Gold:** uma linha por nota de carro (chassi + NF + emissão + planta, a
  chave da Z17). Nota sem ordem na VA05 = `NOT_FOUND`. Recalculada pela data
  de emissão no fim de cada carga da VA05 (ADR-070 do `sap-service`).

## Ordem de aplicação

1. `01_create_stg_va05_sales_order.sql`
2. `02_create_bronze_va05_sales_order.sql`
3. `03_sp_stg_reconcile_va05_sales_order_bronze.sql`
4. `04_create_silver_va05_sales_order_channel.sql`
5. `05_sp_silver_va05_sales_order_channel.sql`
6. `06_create_gold_va05_billing_channel.sql` (01/12/2026)
7. `07_sp_gold_va05_billing_channel.sql` (01/12/2026; carga inicial com
   `CALL bp_datalake.sp_gold_va05_billing_channel('2026-01-01', '<hoje>')`)
8. `08_alter_gold_va05_billing_channel_crm_template.sql` (01/12/2026): colunas
   do template do CRM (divisão, CNPJs, códigos fiscais, PPS). Aplicar antes
   da procedure 07 nova e recarregar 2026 com o mesmo `CALL`.
9. `09_alter_gold_va05_billing_channel_division_code.sql` (01/12/2026): código
   da divisão (`division`) ao lado da descrição. Aplicar antes da procedure 07
   nova e recarregar 2026 com o mesmo `CALL`.

Tudo no schema `bp_datalake`, objetos novos (nada existente é alterado).
Aplicar **antes** do deploy do robô VA05 no `sap-service`.

## Rollback

```sql
DROP PROCEDURE IF EXISTS bp_datalake.sp_gold_va05_billing_channel;
DROP TABLE IF EXISTS bp_datalake.gold_va05_billing_channel;
DROP PROCEDURE IF EXISTS bp_datalake.sp_silver_va05_sales_order_channel;
DROP PROCEDURE IF EXISTS bp_datalake.sp_stg_reconcile_va05_sales_order_bronze;
DROP TABLE IF EXISTS bp_datalake.silver_va05_sales_order_channel;
DROP TABLE IF EXISTS bp_datalake.bronze_va05_sales_order;
DROP TABLE IF EXISTS bp_datalake.stg_va05_sales_order;
```
