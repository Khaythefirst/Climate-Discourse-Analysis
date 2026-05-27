------------------------------------------------------------------------------
-- Data Understanding and Preparation
------------------------------------------------------------------------------

-- Check structure
SELECT * FROM climate_change_dataset
LIMIT 100;

SELECT COUNT(*) FROM climate_change_dataset;

-- Check for date range
SELECT
    MIN(created_at) AS earliest_date,
    MAX(created_at) AS latest_date,
    EXTRACT(YEAR FROM MAX(created_at)) - EXTRACT(YEAR FROM MIN(created_at)) AS year_range
FROM climate_change_dataset;

-- Check nulls
SELECT
	COUNT(*) - COUNT(created_at) AS created_at_nulls,
	COUNT(*) - COUNT(id) AS id_nulls,
	COUNT(*) - COUNT(lng) AS lng_nulls,
	COUNT(*) - COUNT(lat) AS lat_nulls,
	COUNT(*) - COUNT(topic) AS topic_nulls,
	COUNT(*) - COUNT(sentiment) AS sentiment_nulls,
	COUNT(*) - COUNT(stance) AS stance_nulls,
	COUNT(*) - COUNT(gender) AS gender_nulls,
	COUNT(*) - COUNT(temperature_avg) AS temp_nulls,
	COUNT(*) - COUNT(aggressiveness) AS aggressiveness_nulls
FROM climate_change_dataset;

-- Check for distinct category per text column
SELECT
	COUNT(DISTINCT topic) AS dis_topic,
	COUNT(DISTINCT stance) AS dis_stance,
	COUNT(DISTINCT gender) AS dis_gender,
	COUNT(DISTINCT aggressiveness) AS dis_aggressiveness
FROM climate_change_dataset;
	
SELECT DISTINCT topic FROM climate_change_dataset;
SELECT DISTINCT stance FROM climate_change_dataset;
SELECT DISTINCT gender FROM climate_change_dataset;
SELECT DISTINCT aggressiveness FROM climate_change_dataset;

-- Check for duplicates
SELECT id, COUNT(*)
FROM climate_change_dataset
GROUP BY id
HAVING COUNT(*) > 1;

-- Outlier check on numeric columns
SELECT
	MIN(temperature_avg) AS min_temp,
	MAX(temperature_avg) AS max_temp,
	AVG(temperature_avg) AS avg_temp,
	MIN(sentiment) AS min_sentiment,
	MAX(sentiment) AS max_sentiment,
	AVG(sentiment) AS avg_sentiment
FROM climate_change_dataset;



------------------------------------------------------------------------------
-- Data Wrangling and Transformation
------------------------------------------------------------------------------

-- Adding derived time columns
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

-- Standardizing text columns
UPDATE climate_change_dataset
SET
	topic = TRIM(INITCAP(topic)),
	stance = TRIM(INITCAP(stance)),
	gender = TRIM(INITCAP(gender)),
	aggressiveness = TRIM(INITCAP(aggressiveness));

-- spelling correction
UPDATE climate_change_dataset
SET topic = 'Importance Of Human Intervention'
WHERE topic = 'Importance Of Human Intervantion';

-- Inspecting sentiment distribution (percentiles)
SELECT 
    AVG(sentiment) AS avg_sentiment,
    PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY sentiment) AS p25,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY sentiment) AS median,
    PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY sentiment) AS p75
FROM climate_change_dataset;

-- Adding derived sentiment_label column
ALTER TABLE climate_change_dataset
	ADD COLUMN sentiment_label TEXT;

UPDATE climate_change_dataset
SET
	sentiment_label = CASE
		WHEN sentiment >= 0.4 THEN 'Positive'
		WHEN sentiment <= -0.4 THEN 'Negative'
		ELSE 'Neutral'
	END;

-- Approximating region from coordinates using 'Bounding Boxes'
ALTER TABLE climate_change_dataset
	ADD COLUMN region TEXT;

UPDATE climate_change_dataset
SET
	region = CASE
		WHEN lat IS NULL OR lng IS NULL THEN 'Unknown'
		WHEN lat BETWEEN -35 AND 37 AND lng BETWEEN -17 AND 51 THEN 'Africa'
		WHEN lat BETWEEN -90 AND -60 THEN 'Antarctica'
		WHEN lat BETWEEN -10 AND 80 AND lng BETWEEN -170 AND 25 THEN 'Asia'
		WHEN lat BETWEEN -44 AND -9 AND lng BETWEEN 112 AND 154 THEN 'Australia'
		WHEN lat BETWEEN 35 AND 70 AND lng BETWEEN -25 AND 60 THEN 'Europe'
		WHEN lat BETWEEN 7 AND 83 AND lng BETWEEN -180 AND -53 THEN 'North America'
		WHEN lat BETWEEN -55 AND 10 AND lng BETWEEN -80 AND -35 THEN 'South America'
		ELSE 'Other'
	END;

-- Create index to optimize performance
CREATE INDEX idx_created_at ON climate_change_dataset(created_at);
CREATE INDEX idx_topic ON climate_change_dataset(topic);
CREATE INDEX idx_lat_lng ON climate_change_dataset(lat, lng);
CREATE INDEX idx_sentiment_label ON climate_change_dataset(sentiment_label);
CREATE INDEX idx_aggressiveness ON climate_change_dataset(aggressiveness);
CREATE INDEX idx_region ON climate_change_dataset(region);
CREATE INDEX idx_year ON climate_change_dataset(year);

-- Creating two working views 
CREATE OR REPLACE VIEW full_view AS
SELECT
    id,
    created_at,
    year,
    month,
    quarter,
    day_of_week,
    time_period,
    lat,
    lng,
    region,
    topic,
    sentiment,
	sentiment_label,
    stance,
    gender,
    temperature_avg,
    aggressiveness
FROM climate_change_dataset;

CREATE OR REPLACE VIEW regional_view AS
SELECT
    id,
    created_at,
    year,
    month,
    quarter,
    day_of_week,
    time_period,
    lat,
    lng,
    region,
    topic,
    sentiment,
	sentiment_label,
    stance,
    gender,
    temperature_avg,
    aggressiveness
FROM climate_change_dataset
WHERE
	lat IS NOT NULL
	AND lng IS NOT NULL;


------------------------------------------------------------------------------
-- Descriptive Analytics
------------------------------------------------------------------------------
-- How many total records are in the dataset?
SELECT
	COUNT(*) AS total_records,
	MIN(year) AS earliest_year,
	MAX(year) AS latest_year,
	MAX(year) - MIN(year) AS life_span,
	COUNT(DISTINCT topic) AS unique_topic,
	COUNT(DISTINCT stance) AS unique_stance,
	COUNT(DISTINCT gender) AS unique_gender,
	COUNT(DISTINCT region) AS unique_region,
	COUNT(DISTINCT aggressiveness) AS Unique_aggressiveness
FROM climate_change_dataset;

-- How has data volume changed over time, per year?
SELECT
	year,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage,
	COUNT(*) - COALESCE(LAG(COUNT(*)) OVER(ORDER BY year), 0) AS YoY_volume_change
FROM climate_change_dataset
GROUP BY year;

-- Data volume per month across all years (seasonality check)
SELECT 
	month,
	TO_CHAR(TO_DATE(month::TEXT, 'MM'), 'Month') AS month_name,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage
FROM climate_change_dataset
GROUP BY month
ORDER BY percentage_post DESC;

-- Data volume per year × month (full time series)
SELECT 
	year,
	month,
	COUNT(*) AS total_post
FROM climate_change_dataset
GROUP BY year, month
ORDER BY year, month;

-- Topic distribution
SELECT
	topic,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage,
	RANK() OVER(ORDER BY COUNT(*) DESC) AS rank
FROM climate_change_dataset
GROUP BY topic
ORDER BY total_post DESC;

-- Gender distribution
SELECT 
	gender,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage
FROM climate_change_dataset
GROUP BY gender
ORDER BY total_post DESC;

-- Stance distribution
SELECT
	stance,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage
FROM climate_change_dataset
GROUP BY stance
ORDER BY total_post DESC;

-- Distribution of sentiment_label (categorical summary)
SELECT
	sentiment_label,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage
FROM climate_change_dataset
GROUP BY sentiment_label
ORDER BY total_post DESC;

-- Aggression distribution
SELECT
	aggressiveness,
	COUNT(*) AS total_post,
	ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER(), 2) AS percentage
FROM climate_change_dataset
GROUP BY aggressiveness
ORDER BY total_post DESC;

-- Full numeric distribution: mean, median, spread, percentiles
-- And average sentiment across all data
SELECT
    COUNT(*) AS total_records,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS mean_sentiment,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP
          (ORDER BY sentiment)::NUMERIC, 4) AS median_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS std_sentiment,
    ROUND(MIN(sentiment)::NUMERIC, 4) AS min_sentiment,
    ROUND(MAX(sentiment)::NUMERIC, 4) AS max_sentiment,
    ROUND(PERCENTILE_CONT(0.10) WITHIN GROUP
          (ORDER BY sentiment)::NUMERIC, 4) AS p10,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP
          (ORDER BY sentiment)::NUMERIC, 4) AS p25,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP
          (ORDER BY sentiment)::NUMERIC, 4) AS p75,
    ROUND(PERCENTILE_CONT(0.90) WITHIN GROUP
          (ORDER BY sentiment)::NUMERIC, 4) AS p90
FROM climate_change_dataset;

-- Distribution of aggressiveness in the dataset overall, broken down by sentiment label and stance
SELECT
    sentiment_label,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage
FROM full_view
GROUP BY sentiment_label
ORDER BY percentage DESC;

-- Distribution of aggressiveness in the dataset overall, broken down by stance
SELECT
    stance,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage
FROM full_view
GROUP BY stance
ORDER BY percentage DESC;

-- Topics with the highest and lowest average sentiment?
SELECT
    topic,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    MODE() WITHIN GROUP (ORDER BY sentiment_label) AS dominant_label,
FROM full_view
GROUP BY topic
ORDER BY avg_sentiment DESC;

-- Which topics have the highest aggressiveness rate?
SELECT
    topic,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment
FROM full_view
GROUP BY topic
ORDER BY percentage DESC;

-- Sentiment change over the 13 years?
SELECT
    year,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY sentiment)::NUMERIC, 4) AS median_sentiment,
    ROUND(AVG(AVG(sentiment)) OVER (ORDER BY year ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 4) AS rolling_3yr_avg_sentiment,
	COUNT(*) AS total_posts
FROM full_view
GROUP BY year
ORDER BY year;

-- Aggressiveness increased or decreased overthe years
SELECT
    year,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2)AS pct_aggressive,
    ROUND(AVG(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*)) OVER (ORDER BY year ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)::NUMERIC, 2) AS rolling_3yr_pct_agg
FROM full_view
GROUP BY year
ORDER BY year;

-- Years with spikes in activity
WITH yearly_volume AS (
    SELECT
        year,
        COUNT(*) AS total_posts
    FROM full_view
    GROUP BY year
),
stats AS (
    SELECT
        AVG(total_posts) AS avg_volume,
        STDDEV(total_posts) AS std_volume
    FROM yearly_volume
)
SELECT
    y.year,
    y.total_posts,
    ROUND(s.avg_volume::NUMERIC, 0) AS avg_annual_volume,
    ROUND((y.total_posts - s.avg_volume) / s.std_volume, 2) AS z_score,
    CASE
        WHEN y.total_posts > (s.avg_volume + s.std_volume) THEN 'Spike year'
        WHEN y.total_posts < (s.avg_volume - s.std_volume) THEN 'Low volume year'
        ELSE 'Normal'
    END AS volume_flag
FROM yearly_volume y, stats s
ORDER BY y.year;

-- Which days see more aggressive or negative posts
SELECT
    day_of_week,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage
FROM full_view
GROUP BY day_of_week
ORDER BY percentage DESC;

-- D5. Quarterly seasonality on which quarters trend more aggressive or negative
SELECT
    quarter,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage
FROM full_view
GROUP BY quarter
ORDER BY percentage DESC;

-- Which regions have the most data points?
SELECT
    region,
    COUNT(*) AS total_posts,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS percentage
FROM full_view
GROUP BY region
ORDER BY total_posts DESC;

-- Where is the highest aggression concentrated?
SELECT
    region,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    RANK() OVER (ORDER BY COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*) DESC) AS aggression_rank
FROM full_view
GROUP BY region
ORDER BY percentage DESC;



------------------------------------------------------------------------------
-- Diagnostic Analytics
------------------------------------------------------------------------------
-- Comparing the relationship between sentiment and aggressiveness
SELECT
    aggressiveness,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY sentiment)::NUMERIC, 4) AS median_sentiment
FROM full_view
GROUP BY aggressiveness
ORDER BY avg_sentiment;

-- Is there a correlation with temperture and sentiment?
SELECT
    ROUND(CORR(temperature_avg, sentiment)::NUMERIC, 4) AS temp_sentiment_corr,
    COUNT(*) FILTER (WHERE temperature_avg IS NOT NULL) AS temperature
FROM full_view;

-- Do certain stances lead to more aggressive posts?
SELECT
    stance,
    COUNT(*) AS total_posts,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment
FROM full_view
GROUP BY stance
ORDER BY percentage DESC;

-- Which topics drive the most negative sentiment?
SELECT
    topic,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    COUNT(*) FILTER (WHERE sentiment_label = 'Negative') AS negative_posts,
    ROUND(COUNT(*) FILTER (WHERE sentiment_label = 'Negative') * 100.0 / COUNT(*), 2) AS percentage,
    RANK() OVER (ORDER BY AVG(sentiment) ASC) AS most_negative_rank
FROM full_view
GROUP BY topic
ORDER BY percentage DESC;

-- Why are some topics more aggressive than others?
WITH topic_profile AS (
    SELECT
        topic,
        COUNT(*) AS total_posts,
        ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
        ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
        COUNT(DISTINCT stance) AS stance_variety,
        ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
        MODE() WITHIN GROUP (ORDER BY region) AS top_region,
        MODE() WITHIN GROUP (ORDER BY stance) AS dominant_stance
    FROM full_view
    GROUP BY topic
)
SELECT *,
    RANK() OVER (ORDER BY percentage DESC, sentiment_spread DESC) AS divisiveness_rank
FROM topic_profile
ORDER BY divisiveness_rank;

-- Which years were the most divisive overall?
WITH year_stats AS (
    SELECT
        year,
        COUNT(*) AS total_posts,
        ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
        ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
        ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
        COUNT(DISTINCT stance) AS stance_variety
    FROM full_view
    GROUP BY year
)
SELECT *,
    RANK() OVER (ORDER BY percentage DESC, sentiment_spread DESC) AS divisiveness_rank
FROM year_stats
ORDER BY divisiveness_rank;

-- Do certain time periods show more polarised behavior?
SELECT
    time_period,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    COUNT(DISTINCT stance) AS stance_variety,
    ROUND((STDDEV(sentiment) * 100 * 0.5 + COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*) * 0.5)::NUMERIC, 2) AS polarisation_score
FROM full_view
GROUP BY time_period
ORDER BY polarisation_score DESC;

-- How does sentiment differ by gender?
SELECT
    gender,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    MODE() WITHIN GROUP (ORDER BY sentiment_label) AS dominant_sentiment,
    MODE() WITHIN GROUP (ORDER BY stance) AS dominant_stance
FROM full_view
GROUP BY gender
ORDER BY percentage DESC;

-- Gender × Topic sentiment deep-dive
SELECT
    gender,
    topic,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage
FROM full_view
GROUP BY gender, topic
ORDER BY gender, avg_sentiment ASC;

-- Do different stances behave differently in aggressiveness?
SELECT
    stance,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') AS aggressive_posts,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage
FROM full_view
GROUP BY stance
ORDER BY percentage DESC;

-- Why are certain regions more aggressive?
SELECT
    region,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    MODE() WITHIN GROUP (ORDER BY topic) AS top_topic,
    MODE() WITHIN GROUP (ORDER BY stance) AS dominant_stance,
    MODE() WITHIN GROUP (ORDER BY sentiment_label) AS dominant_sentiment
FROM full_view
GROUP BY region
ORDER BY percentage DESC;

-- Do some regions show more polarisation than others?
SELECT
    region,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(STDDEV(sentiment)::NUMERIC, 4) AS sentiment_spread,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS percentage,
    COUNT(DISTINCT stance) AS stance_variety,
    ROUND((STDDEV(sentiment) * 100 * 0.5 + COUNT(*) FILTER (WHERE Aggressiveness = 'Aggressive') * 100.0 / COUNT(*) * 0.5)::NUMERIC, 2) AS polarisation_index,
    RANK() OVER (ORDER BY (STDDEV(sentiment) * 100 * 0.5 + COUNT(*) FILTER (WHERE Aggressiveness = 'Aggressive') * 100.0 / COUNT(*) * 0.5) DESC)AS polarisation_rank
FROM full_view
GROUP BY region
ORDER BY polarisation_rank;

-- Has geographic aggression shifted over time?
SELECT
    region,
    time_period,
    COUNT(*) AS total_posts,
    ROUND(AVG(sentiment)::NUMERIC, 4) AS avg_sentiment,
    ROUND(COUNT(*) FILTER (WHERE aggressiveness = 'Aggressive') * 100.0 / COUNT(*), 2) AS pct_aggressive
FROM full_view
GROUP BY region, time_period
ORDER BY region, time_period;





































































































































































































































































































































