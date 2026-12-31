-- 时间一律存毫秒 BIGINT，避免 Flink、MySQL、Python 三处时区不一致
SET NAMES utf8mb4;
USE er;

-- 明细层：一行一条订单明细，event_id 唯一
CREATE TABLE dwd_orders (
  event_id VARCHAR(32) PRIMARY KEY, invoice VARCHAR(32), stock_code VARCHAR(32),
  quantity INT, price DOUBLE, amount DOUBLE, customer_id VARCHAR(16), country VARCHAR(64),
  order_ts BIGINT, kts BIGINT, app_ver VARCHAR(16), KEY k_kts (kts), KEY k_ots (order_ts)
);
-- 汇总层：10 秒一桶
CREATE TABLE dws_sales (
  win BIGINT PRIMARY KEY, line_cnt BIGINT, order_cnt BIGINT, units BIGINT, amount DOUBLE, null_price BIGINT
);
-- 隔离区：不符合要求的明细
CREATE TABLE quarantine (
  event_id VARCHAR(32) PRIMARY KEY, reason VARCHAR(128), invoice VARCHAR(32), stock_code VARCHAR(32),
  quantity VARCHAR(64), price VARCHAR(64), order_ts VARCHAR(32), kts BIGINT, app_ver VARCHAR(16), KEY k_kts (kts)
);
-- 监测作业写入的质量指标，10 秒一桶（按 Kafka 写入时间）
CREATE TABLE dq_metrics (
  win BIGINT PRIMARY KEY, raw_cnt BIGINT, uniq_cnt BIGINT, null_price BIGINT, null_qty BIGINT, null_sku BIGINT,
  null_customer BIGINT, null_ts BIGINT, bad_price BIGINT, bad_qty BIGINT, log_price DOUBLE, log_qty DOUBLE, late_cnt BIGINT
);
-- 上游对账单：业务系统每 10 秒申报发送了多少条明细（只有条数，没有金额）
CREATE TABLE source_ledger (win BIGINT PRIMARY KEY, sent_cnt BIGINT);
-- 上游发布记录
CREATE TABLE upstream_changes (id INT AUTO_INCREMENT PRIMARY KEY, ts BIGINT, app_ver VARCHAR(16), note VARCHAR(255));
-- 商品历史价格画像
CREATE TABLE sku_profile (stock_code VARCHAR(32) PRIMARY KEY, ref_price DOUBLE, ref_qty DOUBLE, n INT);

-- 系统内部表（Agent 账号无权读取）
CREATE TABLE incidents (id VARCHAR(32) PRIMARY KEY, body JSON, updated BIGINT);
CREATE TABLE audit_log (id INT AUTO_INCREMENT PRIMARY KEY, ts BIGINT, actor VARCHAR(16), action VARCHAR(64), detail TEXT);

CREATE USER 'flink'@'%' IDENTIFIED BY 'flink_local';
GRANT SELECT, INSERT, UPDATE, DELETE ON er.* TO 'flink'@'%';

-- Agent 专用账号：只读，且只能读业务表，读不到影子表以外的内部表和审计日志
CREATE USER 'agent_ro'@'%' IDENTIFIED BY 'agent_local';
GRANT SELECT ON er.dwd_orders TO 'agent_ro'@'%';
GRANT SELECT ON er.dws_sales TO 'agent_ro'@'%';
GRANT SELECT ON er.quarantine TO 'agent_ro'@'%';
GRANT SELECT ON er.dq_metrics TO 'agent_ro'@'%';
GRANT SELECT ON er.source_ledger TO 'agent_ro'@'%';
GRANT SELECT ON er.upstream_changes TO 'agent_ro'@'%';
GRANT SELECT ON er.sku_profile TO 'agent_ro'@'%';
-- 普通问数助手（对照组）账号：只看业务结果
CREATE USER 'ask_ro'@'%' IDENTIFIED BY 'ask_local';
GRANT SELECT ON er.dwd_orders TO 'ask_ro'@'%';
GRANT SELECT ON er.dws_sales TO 'ask_ro'@'%';
