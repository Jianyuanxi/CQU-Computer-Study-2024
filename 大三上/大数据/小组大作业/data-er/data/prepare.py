"""把 UCI Online Retail II 转成重放用的 events.parquet / sku_profile.csv。只需跑一次。"""
import os
import zipfile

import numpy as np
import pandas as pd

here = os.path.dirname(os.path.abspath(__file__))
with zipfile.ZipFile(os.path.join(here, "online_retail_ii.zip")) as z:
    name = [n for n in z.namelist() if n.endswith(".xlsx")][0]
    with z.open(name) as f:
        sheets = pd.read_excel(f, sheet_name=None, dtype={"Invoice": str, "StockCode": str, "Description": str})
raw = pd.concat(sheets.values(), ignore_index=True)
print("原始行数", len(raw))
df = raw.rename(columns={"Invoice": "invoice", "StockCode": "stock_code", "Description": "description",
                         "Quantity": "quantity", "InvoiceDate": "invoice_date", "Price": "price",
                         "Customer ID": "customer_id", "Country": "country"})
df = df.dropna(subset=["invoice", "stock_code"])
df["stock_code"] = df["stock_code"].str.strip().str.upper()
n0 = len(df)
# 只留商品编码（5 位数字开头），去掉邮费、手工调整、银行费等非商品行，以及价格<=0、数量异常大的行
df = df[df["stock_code"].str.match(r"^\d{5}")]
df = df[(df["price"] > 0) & (df["quantity"].abs() <= 3000) & (df["quantity"] != 0)]
print("去掉非商品行和异常行后", len(df), "（去掉", n0 - len(df), "）")
df = df.sort_values(["invoice_date", "invoice"], kind="stable").reset_index(drop=True)
df["customer_id"] = df["customer_id"].map(lambda v: str(int(v)) if pd.notna(v) else "GUEST")
df["invoice_date"] = df["invoice_date"].astype(str)
df["description"] = df["description"].fillna("").str.slice(0, 40)
ok = df[df["quantity"] > 0]
prof = ok.groupby("stock_code").agg(ref_price=("price", "median"), ref_qty=("quantity", "median"), n=("price", "size")).reset_index()
prof = prof[prof["n"] >= 20]
prof.to_csv(os.path.join(here, "sku_profile.csv"), index=False)
df[["invoice", "stock_code", "description", "quantity", "price", "customer_id", "country", "invoice_date"]].to_parquet(
    os.path.join(here, "events.parquet"), index=False)
m = ok.merge(prof, on="stock_code")
r = m["price"] / m["ref_price"]
print("可重放行数", len(df), "取消单占比", round((df["quantity"] < 0).mean(), 4), "商品数", len(prof))
print("价格/历史中位价 超出[0.1,10] 占比", round(((r < 0.1) | (r > 10)).mean(), 5), " 超出[0.2,5]", round(((r < 0.2) | (r > 5)).mean(), 5))
g = np.exp(np.log(ok["price"]).groupby(np.arange(len(ok)) // 1000).mean())
q = np.exp(np.log(ok["quantity"]).groupby(np.arange(len(ok)) // 1000).mean())
print("每千行几何均价 1%/50%/99%:", g.quantile([.01, .5, .99]).round(2).tolist(), " 几何均量:", q.quantile([.01, .5, .99]).round(2).tolist())
