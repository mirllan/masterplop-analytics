-- =====================================================================
-- 07_cashback_mayo_2024.sql
-- RETO PRINCIPAL · Campaña de cashback mayo 2024.
--
-- Reglas de la campaña:
--   * Tarjetas de CRÉDITO emitidas en CHILE.
--   * Compras de MAYO 2024 en comercios FUERA de Chile (ctry_mrch).
--   * Premio: 7% del gasto del mes, con tope de 50 USD POR TARJETA.
--
-- Decisiones clave:
--   1. Se filtra con los campos ya normalizados (product_type y país).
--      Con los datos crudos, 'Credit'/'Credito' o 'Brazil' vs 'Brasil'
--      harían perder tarjetas elegibles o incluir compras locales.
--   2. "Fuera de Chile" se define con ctry_mrch <> 'Chile', como indica
--      el enunciado, y NO con is_xb, que es inconsistente en la base.
--   3. La base del cashback es el gasto NETO de la tarjeta en el periodo
--      (compras - devoluciones). Pagar 7% sobre una compra que luego se
--      devolvió sería un costo que no corresponde. Si el neto es negativo
--      el cashback es 0, nunca negativo.
--   4. El tope se aplica POR TARJETA, después de sumar todas sus
--      compras del mes: LEAST(7% * gasto_neto, 50).
--      Aplicarlo por transacción sería un error.
-- =====================================================================

CREATE OR REPLACE TABLE cashback_por_tarjeta AS
WITH transacciones_elegibles AS (
    SELECT card_id, product_name, amt, tipo_movimiento
    FROM stg_transacciones
    WHERE product_type = 'Crédito'
      AND ctry_card    = 'Chile'
      AND ctry_mrch   <> 'Chile'
      AND prch_date >= DATE '2024-05-01'
      AND prch_date <  DATE '2024-06-01'   -- rango semiabierto: todo mayo
),
gasto_tarjeta AS (
    SELECT
        card_id,
        product_name,
        COUNT(*) FILTER (WHERE tipo_movimiento = 'Compra')          AS compras,
        SUM(amt) FILTER (WHERE tipo_movimiento = 'Compra')          AS monto_compras_usd,
        COALESCE(SUM(amt) FILTER (WHERE tipo_movimiento = 'Devolución'), 0)
                                                                    AS monto_devoluciones_usd,
        SUM(amt)                                                    AS gasto_neto_usd
    FROM transacciones_elegibles
    GROUP BY card_id, product_name
)
SELECT
    *,
    ROUND(GREATEST(gasto_neto_usd, 0) * 0.07, 2)                    AS cashback_sin_tope_usd,
    ROUND(LEAST(GREATEST(gasto_neto_usd, 0) * 0.07, 50), 2)         AS cashback_usd,
    (GREATEST(gasto_neto_usd, 0) * 0.07 > 50)                       AS alcanza_tope
FROM gasto_tarjeta;

-- ---------------------------------------------------------------------
-- Respuesta al reto
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW cashback_resumen AS
SELECT
    COUNT(*)                                        AS tarjetas_con_compras_elegibles,
    COUNT(*) FILTER (WHERE cashback_usd > 0)        AS tarjetas_impactadas,
    COUNT(*) FILTER (WHERE alcanza_tope)            AS tarjetas_en_tope,
    SUM(gasto_neto_usd)                             AS gasto_neto_elegible_usd,
    SUM(cashback_sin_tope_usd)                      AS costo_sin_tope_usd,
    SUM(cashback_usd)                               AS costo_total_cashback_usd,
    SUM(cashback_sin_tope_usd) - SUM(cashback_usd)  AS ahorro_por_tope_usd,
    ROUND(AVG(cashback_usd) FILTER (WHERE cashback_usd > 0), 2)
                                                    AS cashback_promedio_usd
FROM cashback_por_tarjeta;

SELECT * FROM cashback_resumen;

-- Distribución del premio, para entender a quién le llega la campaña
CREATE OR REPLACE VIEW cashback_distribucion AS
SELECT
    CASE
        WHEN cashback_usd = 0   THEN '0 (neto ≤ 0)'
        WHEN cashback_usd < 10  THEN '0 - 10'
        WHEN cashback_usd < 20  THEN '10 - 20'
        WHEN cashback_usd < 30  THEN '20 - 30'
        WHEN cashback_usd < 40  THEN '30 - 40'
        WHEN cashback_usd < 50  THEN '40 - 50'
        ELSE '50 (tope)'
    END                         AS rango_cashback_usd,
    MIN(cashback_usd)           AS orden,
    COUNT(*)                    AS tarjetas,
    SUM(cashback_usd)           AS costo_usd
FROM cashback_por_tarjeta
GROUP BY 1;

SELECT rango_cashback_usd, tarjetas, costo_usd FROM cashback_distribucion ORDER BY orden;

-- ---------------------------------------------------------------------
-- Análisis de sensibilidad: cuánto cambia el resultado según cada
-- decisión. Sirve para mostrarle a la gerencia por qué importa la
-- limpieza y la lectura de la "letra chica".
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW cashback_sensibilidad AS
WITH mayo AS (
    SELECT * FROM stg_transacciones
    WHERE prch_date >= DATE '2024-05-01' AND prch_date < DATE '2024-06-01'
),
escenarios AS (
    -- A) Criterio elegido: datos limpios, ctry_mrch, gasto neto, tope por tarjeta
    SELECT 'A. Criterio aplicado (neto, ctry_mrch, tope 50)' AS escenario, 1 AS orden,
           card_id, SUM(amt) AS base
    FROM mayo
    WHERE product_type = 'Crédito' AND ctry_card = 'Chile' AND ctry_mrch <> 'Chile'
    GROUP BY card_id

    UNION ALL
    -- B) Sin descontar devoluciones (solo compras)
    SELECT 'B. Solo compras, sin descontar devoluciones', 2,
           card_id, SUM(amt)
    FROM mayo
    WHERE product_type = 'Crédito' AND ctry_card = 'Chile' AND ctry_mrch <> 'Chile'
      AND tipo_movimiento = 'Compra'
    GROUP BY card_id

    UNION ALL
    -- C) Usando el flag is_xb original en lugar de ctry_mrch
    SELECT 'C. Usando is_xb en vez de ctry_mrch', 3,
           card_id, SUM(amt)
    FROM mayo
    WHERE product_type = 'Crédito' AND ctry_card = 'Chile' AND is_xb_original = 1
    GROUP BY card_id

    UNION ALL
    -- D) Datos crudos sin normalizar (solo product_type = 'Crédito' literal)
    SELECT 'D. Sin normalizar product_type (solo ''Crédito'')', 4,
           CAST(card_id AS BIGINT), SUM(CAST(amt AS DECIMAL(12,2)))
    FROM raw_transacciones
    WHERE product_type = 'Crédito' AND ctry_card = 'Chile' AND ctry_mrch <> 'Chile'
      AND (prch_date LIKE '%/05/2024' OR prch_date LIKE '%-05-2024')
    GROUP BY CAST(card_id AS BIGINT)
)
SELECT
    escenario,
    orden,
    COUNT(*) FILTER (WHERE base > 0)                          AS tarjetas_impactadas,
    -- Igual que en cashback_por_tarjeta: se redondea a centavos por tarjeta
    -- (lo que efectivamente se abonaría) y luego se suma.
    SUM(ROUND(LEAST(GREATEST(base, 0) * 0.07, 50), 2))        AS costo_con_tope_usd,
    SUM(ROUND(GREATEST(base, 0) * 0.07, 2))                   AS costo_sin_tope_usd
FROM escenarios
GROUP BY escenario, orden;

SELECT escenario, tarjetas_impactadas, costo_con_tope_usd, costo_sin_tope_usd
FROM cashback_sensibilidad ORDER BY orden;
