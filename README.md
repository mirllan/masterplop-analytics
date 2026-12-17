# Masterplop · Desafío Analytics Engineer

**Autor:** Edilson Millan Suárez Gutiérrez · Ingeniero de Software
**Stack:** DuckDB (SQL) · Python (solo para orquestar y exportar) · Dashboard HTML/SVG publicable en GitHub Pages

> 📊 **Dashboard:** `[enlace a GitHub Pages]` · también se puede abrir directamente el archivo `dashboard/index.html`

---

## 1. Respuesta al reto principal: cashback mayo 2024

| Pregunta | Respuesta |
|---|---|
| **Costo total del cashback para Masterplop** | **US$ 178.471,62** |
| **Tarjetas impactadas** | **4.029** tarjetas de crédito chilenas |
| Tarjetas que alcanzan el tope de 50 USD | 2.676 (66,4%) |
| Costo que tendría la campaña sin tope | US$ 512.358,63 |
| Ahorro generado por el tope | US$ 333.887,01 (65%) |

El tope de 50 USD es la variable que más pesa en el costo: dos de cada tres tarjetas lo alcanzan, así que sin él la campaña costaría casi el triple. El detalle de cómo llegué a esta cifra está en la [sección 4](#4-justificación-de-negocio).

---

## 2. Estructura del repositorio

```
masterplop-analytics/
├── data/                       # archivos fuente (db_transac.csv no se versiona por su tamaño, 207 MB)
│   ├── mcg_list.xlsx / diccionario.xlsx
│   └── mcg_list.csv            # maestro de MCG convertido desde mcg_list.xlsx
├── sql/
│   ├── 00_raw.sql              # lectura de fuentes (todo como texto)
│   ├── 01_staging.sql          # limpieza, estandarización y dimensiones
│   ├── 02_kpi_volumen.sql
│   ├── 03_kpi_ticket_trimestral.sql
│   ├── 04_kpi_ticket_regional.sql
│   ├── 05_kpi_top_mcg.sql
│   ├── 06_kpi_contactless.sql
│   ├── 07_cashback_mayo_2024.sql   # reto principal + análisis de sensibilidad
│   └── 08_calidad_datos.sql        # perfilamiento y controles
├── scripts/
│   ├── run_all.py              # ejecuta los .sql en orden y exporta resultados
│   └── build_dashboard.py      # genera dashboard/index.html con los resultados
├── outputs/                    # resultados de cada indicador en CSV + resultados.json
├── dashboard/
│   ├── template.html
│   ├── index.html              # dashboard final (archivo autocontenido)
│   └── assets/masterplop_logo.png
```

### Cómo reproducirlo

```bash
pip install duckdb pandas
# copiar db_transac.csv en data/
python scripts/run_all.py         # ~10 s: corre los 9 scripts y deja los resultados en outputs/
python scripts/build_dashboard.py # genera dashboard/index.html
```

Los `.sql` también se pueden correr uno por uno en DBeaver con una conexión DuckDB en memoria, siempre en orden y con la raíz del repositorio como directorio de trabajo.

### Diseño de capas

Organicé el código en tres capas, al estilo de un proyecto dbt:

1. **RAW** (`00`): vistas sobre los archivos, con todas las columnas leídas como texto. Así ningún formato raro se pierde en una conversión automática y la limpieza queda explícita en el código.
2. **STAGING** (`01`): una sola tabla limpia, `stg_transacciones`, más dos dimensiones (`dim_pais` y `dim_mcg`). Todos los indicadores leen de aquí, así que una regla de limpieza se escribe una sola vez y aplica igual a todo.
3. **MARTS** (`02`–`07`): una vista por indicador. Cada archivo documenta arriba su definición y sus supuestos.

---

## 3. Calidad de datos: lo que encontré y cómo lo resolví

Antes de calcular cualquier indicador perfilé la base (`sql/08_calidad_datos.sql`). Estos fueron los hallazgos:

| # | Problema | Magnitud | Tratamiento |
|---|---|---|---|
| 1 | `product_type` escrito de 6 formas (Credit, Credito, Crédito, Debit, Debito, Débito) | 100% de la base | Se compara en minúscula y sin tildes, y se clasifica por prefijo (`cred%`, `deb%`) |
| 2 | Países con ortografía mixta (Brasil/Brazil, México/Mexico, Perú/Peru, Panamá/Panama, República/Republica Dominicana) | ~1,1 M filas | Dimensión `dim_pais` con nombre canónico y región, cruzada por una llave normalizada |
| 3 | Fechas en dos formatos (`dd/mm/yyyy` y `dd-mm-yyyy`) | 480.896 filas con guion | Se unifica el separador y se parsea con `strptime` |
| 4 | Horas en dos formatos (`hh:mm:ss` y `hh.mm.ss`) | 480.350 filas con punto | Se unifica el separador y se convierte a `TIME` |
| 5 | `mcg_id = 35` no existe en el maestro | 12.000 filas (0,5%) | `LEFT JOIN` y etiqueta "Sin categoría (MCG 35)" |
| 6 | Montos negativos | 2.400 filas (−US$ 427.447) | Se tratan como devoluciones (columna `tipo_movimiento`) |
| 7 | `is_xb` inconsistente: 1,3 M transacciones con país de tarjeta ≠ país de comercio marcadas como `is_xb = 0` | ~54% de la base | Se recalcula `is_xb` comparando los países ya limpios; el original se conserva como `is_xb_original` |
| 8 | El diccionario menciona "Prepago", pero no hay registros de ese tipo | — | Queda contemplado en el `CASE` por si llega en una carga futura |

También verifiqué lo que **sí** está bien: no hay duplicados exactos ni nulos, el periodo va del 1 de enero al 30 de junio de 2024 y cada tarjeta tiene un único producto, tipo y país. Esto último es importante porque permite contar tarjetas con `COUNT(DISTINCT card_id)` sin riesgo de que una tarjeta aparezca en dos grupos. El control final (consulta 9 de `08_calidad_datos.sql`) confirma que el staging conserva las 2.400.000 filas y que ninguna queda sin tipo, país, fecha u hora.

---

## 4. Justificación de negocio

### 4.1 Reto cashback (`sql/07_cashback_mayo_2024.sql`)

La regla tiene cinco condiciones, y cada una se traduce en una instrucción concreta:

| Regla de la campaña | Instrucción SQL | Por qué |
|---|---|---|
| Tarjetas de crédito | `product_type = 'Crédito'` sobre el campo **normalizado** | Con el valor crudo solo se capturaría una de las tres escrituras |
| Chilenas | `ctry_card = 'Chile'` | País de emisión de la tarjeta |
| Compras fuera de Chile | `ctry_mrch <> 'Chile'` | Es el campo que pide el enunciado, y además `is_xb` no es confiable |
| Mayo 2024 | `prch_date >= '2024-05-01' AND prch_date < '2024-06-01'` | Rango semiabierto: incluye todo el 31 de mayo sin depender de horas |
| 7% con tope de 50 USD por tarjeta | `LEAST(GREATEST(SUM(amt), 0) * 0.07, 50)` después de agrupar por `card_id` | El tope es **por tarjeta**, así que se aplica sobre el total del mes y no transacción por transacción |

Tomé además dos decisiones propias:

- **Gasto neto como base.** Si un cliente compra y después devuelve la compra, pagarle el 7% sobre algo que no consumió es un costo injustificado y abre la puerta a abusos. Por eso la base es compras menos devoluciones, y con `GREATEST(..., 0)` una tarjeta con neto negativo recibe 0 en lugar de un cashback negativo.
- **Redondeo a centavos por tarjeta antes de sumar,** porque así se abonaría en la práctica.

**Análisis de sensibilidad:** para dimensionar el impacto de cada decisión calculé el resultado con criterios alternativos.

| Escenario | Tarjetas | Costo con tope |
|---|---:|---:|
| **A. Criterio aplicado** (datos limpios, `ctry_mrch`, gasto neto) | **4.029** | **US$ 178.471,62** |
| B. Sin descontar devoluciones | 4.029 | US$ 178.608,88 |
| C. Usando `is_xb` en vez de `ctry_mrch` | 3.955 | US$ 135.160,88 |
| D. Sin normalizar `product_type` (solo el literal 'Crédito') | 689 | US$ 30.183,05 |

Lectura: las devoluciones cambian poco el resultado (US$ 137) porque la mayoría de tarjetas igual alcanza el tope. Lo que más pesa es la calidad de datos. Usar `is_xb` subestima el costo en 24%. Filtrar el tipo de producto sin normalizar deja fuera al 83% de las tarjetas, y Masterplop terminaría presupuestando una campaña seis veces más barata que la real.

### 4.2 Indicadores

| Indicador | Definición aplicada | Decisión clave |
|---|---|---|
| **Volumen** | `COUNT(DISTINCT card_id)` por trimestre y `product_type` | Una tarjeta está activa si tiene al menos un movimiento en el trimestre. Agrego la apertura por producto (P1–P5) para el dashboard |
| **Ticket trimestral** | Gasto neto ÷ tarjetas de crédito activas, por trimestre | **No** es `AVG(amt)`: eso daría el promedio por transacción y el KPI pide el promedio por tarjeta |
| **Ticket regional** | `AVG(amt)` de compras de crédito por producto, en tarjetas emitidas en Sudamérica | Sudamérica por país de **emisión** (es la cartera de la región). Solo compras, porque una devolución no es una transacción de consumo. Incluyo la mediana como control de asimetría |
| **Top comercios** | Gasto neto por MCG ÷ gasto neto total, Top 10 con `RANK()` | El denominador se calcula con `SUM() OVER ()` sobre todos los MCG **antes** de filtrar el Top 10, para que el % sea sobre el total real |
| **Contactless** | Gasto contactless ÷ gasto total de compras, por país del comercio | Uso el país del **comercio** porque el pago contactless depende del datáfono donde ocurre la compra |

**Criterio general sobre las devoluciones:** restan en los indicadores de **gasto** (ticket trimestral, Top MCG y cashback) porque reflejan el consumo real, y se excluyen en los indicadores **por transacción** o **por medio de pago** (ticket regional y contactless) porque no son una compra.

---

## 5. Resultados principales

**1 · Volumen de tarjetas activas**

| Trimestre | Crédito | Débito |
|---|---:|---:|
| Q1-2024 | 46.747 | 8.224 |
| Q2-2024 | 51.037 | 8.960 |

La base activa crece +9,2% en crédito y +8,9% en débito. Crédito concentra el 85% de las tarjetas activas.

**2 · Ticket trimestral (crédito)**

| Trimestre | Tarjetas | Gasto neto | Ticket por tarjeta |
|---|---:|---:|---:|
| Q1-2024 | 46.747 | US$ 150,96 M | **US$ 3.229,40** |
| Q2-2024 | 51.037 | US$ 256,17 M | **US$ 5.019,38** |

El ticket sube 55%, y la mayor parte del crecimiento viene de un uso más intensivo de cada tarjeta, no de que haya más tarjetas: las transacciones por tarjeta pasan de 19,1 a 22,5, y el gasto mensual por tarjeta pasa de US$ 932 en enero a US$ 2.056 en junio.

**3 · Ticket regional, Sudamérica (crédito)**

| Producto | P1 | P2 | P3 | P4 | P5 |
|---|---:|---:|---:|---:|---:|
| Ticket promedio | US$ 67,72 | US$ 118,46 | US$ 187,15 | US$ 593,29 | US$ 1.010,47 |

Los productos están bien segmentados (P5 tiene un ticket unas 15 veces mayor que P1). Por país hay dos grupos: Argentina, Brasil, Chile y Colombia tienen tickets cerca de 2,5 veces más altos que Bolivia, Ecuador, Paraguay, Perú y Uruguay.

**4 · Top 10 MCG por % de gasto**

| # | MCG | % gasto | % acumulado |
|---:|---|---:|---:|
| 1 | Groceries and Supermarkets | 22,16% | 22,16% |
| 2 | Restaurants and Dining | 17,12% | 39,28% |
| 3 | Entertainment | 13,40% | 52,68% |
| 4 | Travel and Transportation | 10,34% | 63,02% |
| 5 | Clothing and Accessories | 8,11% | 71,13% |
| 6 | Electronics and Appliances | 6,33% | 77,46% |
| 7 | Health and Wellness | 4,93% | 82,39% |
| 8 | Home Improvement | 3,82% | 86,21% |
| 9 | Automotive | 2,97% | 89,18% |
| 10 | Education and Books | 2,31% | 91,49% |

**5 · Adopción contactless:** el 63,7% del gasto total se paga con contactless. Todos los países quedan entre 63,25% (Guatemala) y 65,09% (El Salvador), con Centroamérica a la cabeza. Con una adopción tan pareja, el siguiente paso no es masificar la tecnología sino usarla como canal para la experiencia de pago. La tabla completa está en `outputs/kpi_contactless.csv`.

---

## 6. Dashboard

Construí el tablero como un único archivo HTML autocontenido (`dashboard/index.html`), con los datos y el logo incrustados. Así se publica en GitHub Pages sin servidor y cualquier persona lo abre sin instalar nada ni tener licencias.

- **Colores de marca:** morado `#7C3AED` para crédito y los elementos principales, azul `#1A56DB` para los rankings de una sola serie y amarillo `#FBBF24` para resaltar (el tope del cashback, débito, promedios y las lecturas de negocio).
- Validé la combinación de colores para daltonismo. Morado y azul se confunden entre sí, así que nunca los uso para distinguir dos series en un mismo gráfico. El amarillo tiene bajo contraste sobre blanco, por eso siempre va acompañado de etiquetas con el valor.
- Cada gráfico tiene tooltip al pasar el mouse, un desplegable "Ver datos" con la tabla y una lectura de negocio.
- En contactless usé un gráfico de puntos en vez de barras: como todos los países están entre 63% y 65%, unas barras desde cero se verían iguales, y truncar el eje de un gráfico de barras distorsiona la comparación.

---

## 7. AI Log

Usé un asistente de IA (Claude) como copiloto durante el desafío. Me ayudó a acelerar el perfilamiento, a escribir y depurar el SQL en DuckDB, a armar el dashboard y a revisar la redacción. Revisé cada consulta y cada cifra, y las definiciones de negocio quedaron documentadas para poder defenderlas.

**Prompts que me resultaron útiles**

1. *"Lee las instrucciones del desafío, el diccionario y la base de transacciones, y resúmeme lo que piden y los problemas de calidad que veas."*
   Con esto apareció en minutos el mapa de problemas: las 6 escrituras de `product_type`, los países duplicados, los dos formatos de fecha y hora, el MCG 35 sin maestro y los montos negativos. El truco más útil fue perfilar los formatos reemplazando cada dígito por `9` (`regexp_replace(prch_date, '[0-9]', '9', 'g')`).
2. *"Ayúdame a construir los entregables: SQL por capas, justificación y dashboard con los colores de Masterplop."*
   Partí de una estructura raw → staging → marts al estilo dbt, con una dimensión de países con llave normalizada (`lower(strip_accents())`) en lugar de un `CASE` largo por cada país.

**Momentos en que el modelo me destrabó**

| Situación | Cómo ayudó | Qué hice con eso |
|---|---|---|
| ¿Es confiable `is_xb` para el cashback? | Propuso cruzar `is_xb` contra la comparación de países ya limpios: 1,3 M de inconsistencias | Confirmé que el enunciado pide `ctry_mrch` y agregué el escenario C de sensibilidad para cuantificar el error (−24% de costo) |
| Error de DuckDB `column card_id must appear in the GROUP BY` | Detectó que en el `UNION ALL` de sensibilidad el `GROUP BY 1` apuntaba al nombre del escenario y no a `card_id` | Lo corregí agrupando por la expresión explícita, y desde entonces evito agrupar por posición en consultas con columnas literales |
| El escenario A de sensibilidad no coincidía al centavo con el resumen | Explicó que en un lado redondeaba por tarjeta y en el otro sobre el total | Unifiqué el criterio: redondeo a centavos por tarjeta, que es como se abonaría |
| Colores de marca para dos series | Validó la paleta para daltonismo: morado y azul fallan entre sí; morado y amarillo pasan | Definí la regla de colores del dashboard (sección 6) |

**Lo que verifiqué y decidí sin delegar:** la interpretación de la letra chica (gasto neto, tope por tarjeta, rango de fechas semiabierto), la definición de cada KPI, el criterio sobre las devoluciones y la validación final. Recalculé las cifras clave por una ruta independiente en pandas y coincidieron con el SQL.

---

## 8. Próximos pasos que propondría

- Corregir en origen el maestro de MCG (código 35) y la lógica que genera `is_xb`.
- Estandarizar `product_type` y los nombres de país en la ingesta, con tests (por ejemplo `accepted_values` en dbt) para que no se repita.
- Medir el impacto real de la campaña: comparar el gasto internacional de las tarjetas chilenas de crédito en mayo contra abril y junio, y contra un grupo de control (por ejemplo, tarjetas de crédito de otros países).
