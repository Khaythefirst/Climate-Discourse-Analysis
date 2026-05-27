# Climate Change Twitter Discourse Analysis (2006–2019)

> **Role:** Data Analyst (Intern)
> 
> **Client:** Climate Research Organisation
> 
> **Stack:** PostgreSQL & Power BI
> 
> **Scale:** 15,789,411 records. 13 years. 10 topics. 7 regions

---

## Project Overview

A climate research organisation needed to understand two things before a policy briefing: how public sentiment and stance had shifted over 13 years of online discourse, and which topics and regions were driving the most divisive or aggressive conversations.

This project covers the full data pipeline, from raw ingestion and quality assessment in PostgreSQL, through feature engineering and multi-dimensional analytics, to a 3-page interactive Power BI dashboard published for non-technical stakeholders.

No Python was used at any stage. All transformation, analysis, and aggregation was performed in SQL.

---

## Live Dashboard

[**View Interactive Dashboard**](https://app.powerbi.com/view?r=eyJrIjoiZDc2MjVmZjMtMTAwNS00ZGM1LTlmNjgtODJhOTIzM2I1NzQ4IiwidCI6IjM1YmEzNjIzLWQzNDgtNDAxMi04OTkwLWMxNWI2YThlNGRkNCJ9)

---

## Dataset

**Source:** [Climate Change Twitter Dataset, Mendeley Data](https://data.mendeley.com/datasets/mw8yd7z9wc/2)

A single table of over 15.8 million tweets, each tagged with:

| Column | Description |
|---|---|
| `created_at` | Tweet timestamp |
| `id` | Unique tweet identifier |
| `lat` / `lng` | Geolocation coordinates |
| `topic` | Climate discourse category (10 unique values) |
| `sentiment` | Continuous score: –1 (very negative) to +1 (very positive) |
| `stance` | Believer/Neutral/Denier |
| `gender` | Author gender classification |
| `temperature_avg` | Average environmental temperature at post location |
| `aggressiveness` | Aggressive/Not Aggressive label |

---

## Files in This Repository

```
├── climate_change_queries.sql # Full SQL pipeline
├── report.pdf # Structured analysis report
└── README.md
```

---

## Pipeline Walkthrough

### Phase 1: Data Understanding & Preparation

Before any transformation, the raw dataset was profiled to establish baseline quality.

```sql
-- Total record count
SELECT COUNT(*) FROM climate_change_dataset;

-- Date range
SELECT
    MIN(created_at) AS earliest_date,
    MAX(created_at) AS latest_date,
    EXTRACT(YEAR FROM MAX(created_at)) - EXTRACT(YEAR FROM MIN(created_at)) AS year_range
FROM climate_change_dataset;

-- Full null audit across all columns
SELECT
    COUNT(*) - COUNT(created_at) AS created_at_nulls,
    COUNT(*) - COUNT(lng) AS lng_nulls,
    COUNT(*) - COUNT(lat) AS lat_nulls,
    COUNT(*) - COUNT(temperature_avg) AS temp_nulls
    -- ...
FROM climate_change_dataset;
```

**Findings:**
- Missing values confirmed in `lat`, `lng`, and `temperature_avg`, geographic and temperature fields only
- No duplicate `id` values — dataset is structurally clean
- Sentiment values fall within expected –1 to +1 range; no numeric outliers
- Categorical inconsistencies detected in `topic` column (casing, spacing, one spelling error)

---

### Phase 2: Data Wrangling & Transformation

Seven derived columns were added to enable temporal, categorical, and geographic analysis.

**Time-based feature engineering:**
```sql
ALTER TABLE climate_change_dataset
    ADD COLUMN year INT,
    ADD COLUMN month INT,
    ADD COLUMN quarter INT,
    ADD COLUMN day_of_week TEXT,
    ADD COLUMN time_period TEXT;

UPDATE climate_change_dataset
SET
    year = EXTRACT(YEAR FROM created_at),
    month = EXTRACT(MONTH FROM created_at),
    quarter = EXTRACT(QUARTER FROM created_at),
    day_of_week = TO_CHAR(created_at, 'Day'),
    time_period = CASE
        WHEN EXTRACT(YEAR FROM created_at) BETWEEN 2006 AND 2010 THEN 'Early (2006-2010)'
        WHEN EXTRACT(YEAR FROM created_at) BETWEEN 2011 AND 2015 THEN 'Mid (2011-2015)'
        WHEN EXTRACT(YEAR FROM created_at) BETWEEN 2016 AND 2019 THEN 'Late (2016-2019)'
    END;
```

**Sentiment categorisation:**
```sql
ALTER TABLE climate_change_dataset ADD COLUMN sentiment_label TEXT;

UPDATE climate_change_dataset
SET sentiment_label = CASE
    WHEN sentiment >=  0.4 THEN 'Positive'
    WHEN sentiment <= -0.4 THEN 'Negative'
    ELSE 'Neutral'
END;
```

**Geographic region mapping from raw lat/lng bounding boxes:**
```sql
ALTER TABLE climate_change_dataset ADD COLUMN region TEXT;

UPDATE climate_change_dataset
SET region = CASE
    WHEN lat IS NULL OR lng IS NULL THEN 'Unknown'
    WHEN lat BETWEEN -35 AND  37 AND lng BETWEEN  -17 AND  51 THEN 'Africa'
    WHEN lat BETWEEN -90 AND -60 THEN 'Antarctica'
    WHEN lat BETWEEN -10 AND  80 AND lng BETWEEN -170 AND  25 THEN 'Asia'
    WHEN lat BETWEEN -44 AND  -9 AND lng BETWEEN  112 AND 154 THEN 'Australia'
    WHEN lat BETWEEN  35 AND  70 AND lng BETWEEN  -25 AND  60 THEN 'Europe'
    WHEN lat BETWEEN   7 AND  83 AND lng BETWEEN -180 AND -53 THEN 'North America'
    WHEN lat BETWEEN -55 AND  10 AND lng BETWEEN  -80 AND -35 THEN 'South America'
    ELSE 'Other'
END;
```

**Spelling correction (silent data quality issue):**
```sql
UPDATE climate_change_dataset
SET topic = 'Importance Of Human Intervention'
WHERE topic = 'Importance Of Human Intervantion';
```
> Without this fix, the topic would have appeared as two separate categories in every aggregation and dashboard visual.

**Performance indexing (7 indexes on a 15M-row table):**
```sql
CREATE INDEX idx_created_at ON climate_change_dataset(created_at);
CREATE INDEX idx_topic ON climate_change_dataset(topic);
CREATE INDEX idx_lat_lng ON climate_change_dataset(lat, lng);
CREATE INDEX idx_sentiment_label ON climate_change_dataset(sentiment_label);
CREATE INDEX idx_aggressiveness ON climate_change_dataset(aggressiveness);
CREATE INDEX idx_region ON climate_change_dataset(region);
CREATE INDEX idx_year ON climate_change_dataset(year);
```

**Two analytical views created:**
- `full_view`: all cleaned and transformed columns; used for all analytics and Power BI connection
- `regional_view`: filtered to records with non-null coordinates only; used for geographic analysis

---

### Phase 3: Descriptive Analytics

Key summary queries covering volume, distribution, and baseline statistics across all dimensions.

**Annual volume with year-over-year change:**
```sql
SELECT
    year,
    COUNT(*) AS total_posts,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS percentage,
    COUNT(*) - COALESCE(LAG(COUNT(*)) OVER(ORDER BY year), 0) AS yoy_volume_change
FROM climate_change_dataset
GROUP BY year;
```

**Full sentiment distribution (percentiles):**
```sql
SELECT
    ROUND(AVG(sentiment)::NUMERIC, 4) AS mean_sentiment,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY sentiment)::NUMERIC, 4) AS median_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS std_sentiment,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY sentiment)::NUMERIC, 4) AS p25,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY sentiment)::NUMERIC, 4) AS p75
FROM climate_change_dataset;
```

**Aggressiveness rate by sentiment label:**
```sql
SELECT
    sentiment_label,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS pct_aggressive
FROM full_view
GROUP BY sentiment_label
ORDER BY pct_aggressive DESC;
```

---

### Phase 4: Diagnostic Analytics

Moving from description to explanation, why certain patterns occur.

**Temperature–sentiment correlation (hypothesis test):**
```sql
SELECT
    ROUND(CORR(temperature_avg, sentiment)::NUMERIC, 4) AS temp_sentiment_corr,
    COUNT(*) FILTER (WHERE temperature_avg IS NOT NULL)  AS valid_records
FROM full_view;
-- Result: r ≈ 0 — temperature is not a meaningful predictor of sentiment or aggressiveness
```

**Topic divisiveness ranking (composite score):**
```sql
WITH topic_profile AS (
    SELECT
        topic,
        COUNT(*) AS total_posts,
        ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
        ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
        COUNT(DISTINCT stance) AS stance_variety,
        ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS pct_aggressive,
        MODE() WITHIN GROUP (ORDER BY stance) AS dominant_stance
    FROM full_view
    GROUP BY topic
)
SELECT *,
    RANK() OVER (ORDER BY pct_aggressive DESC, sentiment_spread DESC) AS divisiveness_rank
FROM topic_profile
ORDER BY divisiveness_rank;
```

**Regional polarisation index:**
```sql
SELECT
    region,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS pct_aggressive,
    ROUND((STDDEV(sentiment) * 100 * 0.5
        + COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*) * 0.5
    )::NUMERIC, 2) AS polarisation_index,
    RANK() OVER (
        ORDER BY (STDDEV(sentiment) * 100 * 0.5
            + COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*) * 0.5
        ) DESC
    ) AS polarisation_rank
FROM full_view
GROUP BY region
ORDER BY polarisation_rank;
```

**Z-score spike detection for annual volume:**
```sql
WITH yearly_volume AS (
    SELECT year, COUNT(*) AS total_posts FROM full_view GROUP BY year
),
stats AS (
    SELECT AVG(total_posts) AS avg_volume, STDDEV(total_posts) AS std_volume FROM yearly_volume
)
SELECT
    y.year,
    y.total_posts,
    ROUND((y.total_posts - s.avg_volume) / s.std_volume, 2) AS z_score,
    CASE
        WHEN y.total_posts > (s.avg_volume + s.std_volume) THEN 'Spike Year'
        WHEN y.total_posts < (s.avg_volume - s.std_volume) THEN 'Low Volume Year'
        ELSE 'Normal'
    END AS volume_flag
FROM yearly_volume y, stats s
ORDER BY y.year;
```

---

## Dashboard Structure (Power BI)

The dashboard is organised into three pages, all connected to `full_view`. Three global slicers, **Year**, **Stance**, and **Region**, are synchronised across all pages.

**Page 1: Overview**
High-level snapshot: total posts, % aggressive, average sentiment, most active year. Line chart of post volume by year, donut charts for sentiment and aggressiveness split, bar chart of topics by frequency.

**Page 2: Analysis**
Sentiment and aggressiveness deep-dive: trends over time, aggressiveness by topic and gender, stance comparison, topic sentiment ranking.

**Page 3: Patterns**
Temporal and geographic patterns: monthly post distribution, aggressiveness by day of week and quarter, regional sentiment and aggression comparison.

---

## Key Findings

**1. Volume is concentrated, not distributed**
2018 alone accounts for 39.64% of all posts, a single-year outlier. Aggregate statistics must be interpreted with this in mind.

**2. Sentiment is near-neutral overall, but highly variable underneath**
Average sentiment is 0.0025. This global neutrality masks wide variation by topic, Politics, and Donald Trump vs. Science are consistently negative (>36% negative posts), while Importance of Human Intervention remains positive.

**3. Stance is the strongest structural predictor of aggressiveness**
Denier posts is 42.65% aggressive and believer posts is 27.33% aggressive. A 15-percentage-point gap driven by positional identity, not topic alone.

**4. Political topics dominate aggression**

| Topic | Aggressive Posts |
|---|---|
| Politics | 43.39% |
| Donald Trump vs. Science | 40.30% |
| Ideological Positions on Global Warming | 34.88% |

**5. Temperature has no relationship with aggression**
Pearson r ≈ 0 between `temperature_avg` and `sentiment`. The environmental heat hypothesis is not supported by this dataset.

**6. Discourse moderated over time, but remained polarised**
Aggressiveness peaked at >35% in 2007 - 2008 and declined modestly through 2019. However, sentiment spread and stance diversity remained high throughout, less hostile but no more unified.

**7. Gender is not a primary driver**
Male posts is 29.53% aggressive and female posts is 27.38%. The same topics drive negativity across all gender groups, topic is the dominant variable, not gender.

---

## Recommendations

1. **Moderate political topics selectively:** Politics and Trump vs. Science together account for a disproportionate share of aggressive content. Platform-level moderation tools should prioritise these categories.

2. **Treat Denier-stance content as a higher-risk signal:** Denier posts are structurally more aggressive regardless of topic. Stance-aware moderation classifiers would outperform topic-only filters.

3. **Do not use temperature as a moderation trigger:** Environmental temperature shows no statistical relationship with discourse intensity. Resources should be directed toward stance and topic signals instead.

4. **Investigate 2018 separately:** Its volume (39.64% of all records) is a statistical outlier. Any model or insight trained on this dataset without isolating 2018 risks being dominated by a single year's dynamics.

5. **Expand geographic data collection:** 66.39% of records have unknown location. Geospatial insights are currently limited by missing coordinates, improved location capture would significantly strengthen regional analysis.

---

## Tools & Methods

- **PostgreSQL**: data ingestion, null audits, feature engineering, indexing, view creation, all descriptive and diagnostic analytics
- **Power BI**: dashboard design, DAX measures, cross-page slicers, interactive filtering
- **Window Functions**: `LAG()`, `RANK()`, `OVER()`, rolling averages, z-score detection
- **Aggregate Filters**: `COUNT(*) FILTER (WHERE ...)` for conditional aggregation without subqueries
- **Statistical Functions**: `CORR()`, `STDDEV()`, `PERCENTILE_CONT()`, `MODE()`

---

## Data Source

Effrosynidis, D., Karasakalidis, A.I., Sylaios, G., Arampatzis, A. (2022). *The climate change Twitter dataset*. Expert Systems with Applications. Mendeley Data, V2. [https://data.mendeley.com/datasets/mw8yd7z9wc/2](https://data.mendeley.com/datasets/mw8yd7z9wc/2)
