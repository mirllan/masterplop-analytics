-- =====================================================================
-- 03_kpi_ticket_trimestral.sql
-- KPI 2 · Ticket trimestral: gasto promedio por tarjeta de crédito
-- en cada trimestre.
--
-- Definición: gasto neto del trimestre (compras - devoluciones) dividido
-- por el número de tarjetas de crédito activas en ese trimestre.
-- No es un AVG(amt): eso daría el promedio por transacción, no por tarjeta.
-- =====================================================================

CREATE OR REPLACE VIEW kpi_ticket_trimestral AS
SELECT
    trimestre,
    COUNT(DISTINCT card_id)                                   AS tarjetas_credito_activas,
    SUM(amt)                                                  AS gasto_neto_usd,
    ROUND(SUM(amt) / COUNT(DISTINCT card_id), 2)              AS ticket_promedio_por_tarjeta_usd,
    -- Referencia: cuántas transacciones hace en promedio cada tarjeta
    ROUND(COUNT(*) * 1.0 / COUNT(DISTINCT card_id), 1)        AS transacciones_por_tarjeta
FROM stg_transacciones
WHERE product_type = 'Crédito'
GROUP BY trimestre;

SELECT * FROM kpi_ticket_trimestral ORDER BY trimestre;

-- Complemento: evolución mensual del gasto y tarjetas activas.
-- Ayuda a explicar por qué el ticket del Q2 es mayor que el del Q1.
CREATE OR REPLACE VIEW tendencia_mensual AS
SELECT
    anio,
    mes,
    product_type,
    COUNT(DISTINCT card_id)                       AS tarjetas_activas,
    SUM(amt)                                      AS gasto_neto_usd,
    ROUND(SUM(amt) / COUNT(DISTINCT card_id), 2)  AS gasto_por_tarjeta_usd
FROM stg_transacciones
GROUP BY anio, mes, product_type;

SELECT * FROM tendencia_mensual ORDER BY anio, mes, product_type;
