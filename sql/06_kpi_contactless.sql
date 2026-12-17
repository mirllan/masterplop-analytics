-- =====================================================================
-- 06_kpi_contactless.sql
-- KPI 5 · Adopción tecnológica: porcentaje de gasto contactless
-- ordenado por país.
--
-- Supuestos:
--   * País = país del comercio (ctry_mrch): el pago contactless depende
--     de que el datáfono del comercio lo soporte, así que mide la
--     adopción de la tecnología donde ocurre la compra.
--   * Solo compras: el indicador describe con qué medio se pagó; las
--     devoluciones no son un pago.
-- =====================================================================

CREATE OR REPLACE VIEW kpi_contactless AS
SELECT
    ctry_mrch                                                        AS pais,
    region_mrch                                                      AS region,
    SUM(amt)                                                         AS gasto_total_usd,
    SUM(CASE WHEN is_contactless = 1 THEN amt ELSE 0 END)            AS gasto_contactless_usd,
    ROUND(100.0 * SUM(CASE WHEN is_contactless = 1 THEN amt ELSE 0 END)
                / SUM(amt), 2)                                       AS pct_gasto_contactless
FROM stg_transacciones
WHERE tipo_movimiento = 'Compra'
GROUP BY ctry_mrch, region_mrch;

SELECT * FROM kpi_contactless ORDER BY pct_gasto_contactless DESC;
