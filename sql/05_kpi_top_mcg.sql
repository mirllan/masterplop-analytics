-- =====================================================================
-- 05_kpi_top_mcg.sql
-- KPI 4 · Top comercios: ranking Top 10 de porcentaje de gasto por
-- nombre de MCG (Merchant Category Group).
--
-- Definición: participación del gasto neto de cada MCG sobre el gasto
-- neto total de la base (todos los productos y países).
-- El denominador se calcula con una función de ventana sobre todos los
-- MCG, ANTES de filtrar el Top 10, para que el % sea sobre el total real.
-- =====================================================================

CREATE OR REPLACE VIEW kpi_top_mcg AS
WITH gasto_mcg AS (
    SELECT
        mcg_id,
        mcg_name,
        SUM(amt) AS gasto_neto_usd,
        COUNT(*) AS transacciones
    FROM stg_transacciones
    GROUP BY mcg_id, mcg_name
),
ranking AS (
    SELECT
        *,
        ROUND(100.0 * gasto_neto_usd / SUM(gasto_neto_usd) OVER (), 2) AS pct_gasto,
        RANK() OVER (ORDER BY gasto_neto_usd DESC)                      AS ranking
    FROM gasto_mcg
)
SELECT
    ranking,
    mcg_id,
    mcg_name,
    gasto_neto_usd,
    transacciones,
    pct_gasto,
    ROUND(SUM(pct_gasto) OVER (ORDER BY ranking), 2) AS pct_acumulado
FROM ranking;

SELECT * FROM kpi_top_mcg WHERE ranking <= 10 ORDER BY ranking;
