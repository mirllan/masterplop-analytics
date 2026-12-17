-- =====================================================================
-- 02_kpi_volumen.sql
-- KPI 1 · Volumen: cantidad de tarjetas por tipo que realizaron
-- transacciones en cada trimestre.
--
-- Definición: una tarjeta cuenta como "activa" en el trimestre si tiene
-- al menos un movimiento (compra o devolución). Se usa COUNT(DISTINCT)
-- porque una misma tarjeta transa muchas veces en el trimestre.
-- =====================================================================

-- Vista principal: por tipo de producto (Crédito / Débito)
CREATE OR REPLACE VIEW kpi_volumen AS
SELECT
    trimestre,
    product_type,
    COUNT(DISTINCT card_id) AS tarjetas_activas,
    COUNT(*)                AS transacciones
FROM stg_transacciones
GROUP BY trimestre, product_type;

SELECT * FROM kpi_volumen ORDER BY trimestre, product_type;

-- Apertura complementaria por producto (P1..P5), útil para el dashboard
CREATE OR REPLACE VIEW kpi_volumen_producto AS
SELECT
    trimestre,
    product_type,
    product_name,
    COUNT(DISTINCT card_id) AS tarjetas_activas
FROM stg_transacciones
GROUP BY trimestre, product_type, product_name;

SELECT * FROM kpi_volumen_producto ORDER BY trimestre, product_type, product_name;
