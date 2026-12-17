-- =====================================================================
-- 04_kpi_ticket_regional.sql
-- KPI 3 · Ticket regional: monto de transacción promedio de tarjetas de
-- crédito por producto en países de Sudamérica.
--
-- Supuestos:
--   * "Países de Sudamérica" se interpreta por el país de EMISIÓN de la
--     tarjeta (ctry_card), porque el indicador habla de la cartera de
--     tarjetas de la región. La región sale de dim_pais.
--   * Es un promedio por transacción, así que se consideran solo compras
--     (amt >= 0). Una devolución no es una transacción de consumo y
--     bajaría artificialmente el ticket.
-- =====================================================================

CREATE OR REPLACE VIEW kpi_ticket_regional AS
SELECT
    product_name,
    COUNT(*)                    AS compras,
    COUNT(DISTINCT card_id)     AS tarjetas,
    ROUND(AVG(amt), 2)          AS ticket_promedio_usd,
    ROUND(MEDIAN(amt), 2)       AS ticket_mediana_usd
FROM stg_transacciones
WHERE product_type = 'Crédito'
  AND region_card  = 'Sudamérica'
  AND tipo_movimiento = 'Compra'
GROUP BY product_name;

SELECT * FROM kpi_ticket_regional ORDER BY product_name;

-- Apertura por país y producto (para el mapa de calor del dashboard)
CREATE OR REPLACE VIEW kpi_ticket_regional_pais AS
SELECT
    ctry_card               AS pais,
    product_name,
    ROUND(AVG(amt), 2)      AS ticket_promedio_usd,
    COUNT(*)                AS compras
FROM stg_transacciones
WHERE product_type = 'Crédito'
  AND region_card  = 'Sudamérica'
  AND tipo_movimiento = 'Compra'
GROUP BY ctry_card, product_name;

SELECT * FROM kpi_ticket_regional_pais ORDER BY pais, product_name;
