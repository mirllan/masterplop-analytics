-- =====================================================================
-- 08_calidad_datos.sql
-- Perfilamiento y controles de calidad. Lo corrí antes de construir el
-- staging para decidir qué limpiar, y después para validar el resultado.
-- =====================================================================

-- 1. Valores distintos de product_type en la fuente
SELECT product_type, COUNT(*) AS registros
FROM raw_transacciones GROUP BY 1 ORDER BY 2 DESC;

-- 2. Formatos de fecha y hora (cada dígito se reemplaza por '9')
SELECT regexp_replace(prch_date, '[0-9]', '9', 'g') AS formato_fecha, COUNT(*)
FROM raw_transacciones GROUP BY 1;
SELECT regexp_replace(prch_time, '[0-9]', '9', 'g') AS formato_hora, COUNT(*)
FROM raw_transacciones GROUP BY 1;

-- 3. Países escritos de varias formas
SELECT ctry_card, COUNT(*) FROM raw_transacciones GROUP BY 1 ORDER BY 1;

-- 4. MCG sin correspondencia en el maestro
SELECT t.mcg_id, COUNT(*) AS registros
FROM raw_transacciones t
LEFT JOIN raw_mcg m ON m.mcg = t.mcg_id
WHERE m.mcg IS NULL
GROUP BY 1;

-- 5. Montos negativos (devoluciones)
SELECT COUNT(*) AS registros, SUM(CAST(amt AS DECIMAL(12,2))) AS monto
FROM raw_transacciones WHERE CAST(amt AS DOUBLE) < 0;

-- 6. Consistencia de is_xb contra los países normalizados
SELECT is_xb_original, (ctry_card <> ctry_mrch) AS paises_distintos, COUNT(*)
FROM stg_transacciones GROUP BY ALL ORDER BY ALL;

-- 7. Duplicados exactos y nulos
SELECT COUNT(*) - COUNT(DISTINCT (card_id, product_name, product_type, amt, is_xb,
       is_contactless, prch_date, prch_time, ctry_card, ctry_mrch, mrch, mcg_id))
       AS duplicados_exactos
FROM raw_transacciones;

-- 8. Una tarjeta = un producto, un tipo y un país (llave de negocio estable)
SELECT
    COUNT(*) FILTER (WHERE n_prod > 1) AS tarjetas_multiproducto,
    COUNT(*) FILTER (WHERE n_tipo > 1) AS tarjetas_multitipo,
    COUNT(*) FILTER (WHERE n_pais > 1) AS tarjetas_multipais
FROM (
    SELECT card_id,
           COUNT(DISTINCT product_name) AS n_prod,
           COUNT(DISTINCT product_type) AS n_tipo,
           COUNT(DISTINCT ctry_card)    AS n_pais
    FROM stg_transacciones GROUP BY card_id
);

-- 9. Controles post-limpieza: nada debe quedar sin clasificar
SELECT
    COUNT(*)                                             AS filas_stg,
    (SELECT COUNT(*) FROM raw_transacciones)             AS filas_raw,
    COUNT(*) FILTER (WHERE product_type = 'No identificado') AS tipo_sin_clasificar,
    COUNT(*) FILTER (WHERE ctry_card IS NULL OR ctry_mrch IS NULL) AS pais_sin_mapear,
    COUNT(*) FILTER (WHERE prch_date IS NULL OR prch_time IS NULL) AS fecha_hora_nula,
    MIN(prch_date) AS fecha_min, MAX(prch_date) AS fecha_max
FROM stg_transacciones;
