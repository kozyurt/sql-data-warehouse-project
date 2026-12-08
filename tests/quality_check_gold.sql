SELECT *
FROM silver.crm_cust_info --şimdi gidip altın katmanda gösterilmesini istediğimiz katmanları seçeceğiz

SELECT
ci.cst_id,
ci.cst_key,
ci.cst_firstname,
ci.cst_lastname,
ca.bdate,
la.cntry,
ci.cst_marital_status,
ci.cst_gndr,
ci.cst_create_date,
ca.gen
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
ON ci.cst_key = la.cid

--KONTROL: ilk tabloda duplicate olmasa bile, birden fazla bağlantı yaptıktan sonra
--duplicate görmeye başlayabilirsiniz. 1to1, 1toMany, ManytoMany gibi ilişkilere sahip olabilirsiniz.
--Aşağıdaki kontrol uygulabilir.
SELECT t.cst_id, COUNT(*) FROM(
	SELECT
	ci.cst_id,
	ci.cst_key,
	ci.cst_firstname,
	ci.cst_lastname,
	ca.bdate,
	la.cntry,
	ci.cst_marital_status,
	ci.cst_gndr,
	ci.cst_create_date
	FROM silver.crm_cust_info ci
	LEFT JOIN silver.erp_cust_az12 ca
	ON ci.cst_key = ca.cid
	LEFT JOIN silver.erp_loc_a101 la
	ON ci.cst_key = la.cid
)t
GROUP BY t.cst_id
HAVING COUNT(*) > 1

--iki tane gender sütunumuz var, şimdi burda bir data entegrasyonu yapacağız.

SELECT
ci.cst_gndr,
ca.gen,
CASE 
	 WHEN ci.cst_gndr != 'Unknown' THEN ci.cst_gndr
	 ELSE COALESCE(ca.gen, 'Unknown')
END AS new_gen
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
ON ci.cst_key = la.cid
ORDER BY 1,2
--1.tüm NULL değerleri silver layer da doldurmamıza rağmen bazı değerler NULL gelebiliyor. 
--Joinleme aşamasında böyle sorunlarla karşılaşabiliyoruz.
--2.crm kaynağındaki değerin Female erp kaynağındaki değerin Male olduğu kayıtlar var.
--burada iş birimleriyle konuşup hangi kaynaktaki bilginin bu durumda daha geçerli oluduğunu sorabiliriz.


--sütun isimlerini anlamlı kılmak
SELECT
ci.cst_id AS customer_id,
ci.cst_key AS customer_number,
ci.cst_firstname AS first_name,
ci.cst_lastname AS last_name,
la.cntry AS country,
ci.cst_marital_status AS marital_status,
CASE 
	 WHEN ci.cst_gndr != 'Unknown' THEN ci.cst_gndr
	 ELSE COALESCE(ca.gen, 'Unknown')
END AS gender,
ca.bdate birthdate,
ci.cst_create_date AS create_date
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
ON ci.cst_key = la.cid;

--Şimdi bu objectlerle ilgili bir karara geldik, Dimension or Fact?
--Dimension: Bir nesne hakkında tanımlayıcı bilgiler verir
--Burda da görüldüpü üzere customer hakkında açıklayıcı bilgiler var.
--Şimdi yeni bir dimension oluşturuyorsanız, dimension için her zaman için bir PK ya ihtiyac var
--bu tabloda customer_id bunu karşılıyor fakat böyle bir şeye sahip değilsek, yeni bir PK oluşturmamız lazım: SURROGATE KEYS
--SURROGATE KEYS: Kaydı benzersiz kılmak için her kayda atanan ve sistem tardından oluşturulan benzersız tanımlayıcılardır.
--Daha önce söylediğimiz gibi Gold Layerda Tablolar değil View lar oluşturucağız.

CREATE VIEW gold.dim_customer AS
SELECT
ROW_NUMBER() OVER(ORDER BY cst_id) AS customer_key,
ci.cst_id AS customer_id,
ci.cst_key AS customer_number,
ci.cst_firstname AS first_name,
ci.cst_lastname AS last_name,
la.cntry AS country,
ci.cst_marital_status AS marital_status,
CASE 
	 WHEN ci.cst_gndr != 'Unknown' THEN ci.cst_gndr
	 ELSE COALESCE(ca.gen, 'Unknown')
END AS gender,
ca.bdate birthdate,
ci.cst_create_date AS create_date
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
ON ci.cst_key = la.cid

--------------------------
SELECT
pn.prd_id,
pn.cat_id,
pn.prd_key,
pn.prd_nm,
pn.prd_cost,
pn.prd_line,
pn.prd_start_dt,
pc.cat,
pc.subcat,
pc.maintenance
FROM silver.crm_prd_info pn
LEFT JOIN silver.erp_px_cat_g1v2 pc
ON pn.cat_id = pc.id
WHERE pn.prd_end_dt IS NULL; --Filter out all historical data

--Duplicate Test ve Isim Duzeltme

SELECT prd_key, COUNT(*) FROM
	(SELECT
	pn.prd_id AS product_id,
	pn.prd_key AS product_number,
	pn.prd_nm AS product_name,
	pn.cat_id AS category_id,
	pc.cat AS category,
	pc.subcat AS subcategory,
	pc.maintenance,
	pn.prd_cost AS cost,
	pn.prd_line AS product_line,
	pn.prd_start_dt AS start_date
	FROM silver.crm_prd_info pn
	LEFT JOIN silver.erp_px_cat_g1v2 pc
	ON pn.cat_id = pc.id
	WHERE pn.prd_end_dt IS NULL)t
GROUP BY product_nu;

--Dimension or Fact? Ürünlerle ilgili pek çok açıklamamız var. Tüm bu bilgiler Business Object tanımlamaktır
--Transaction, event gibi farklı key ve id ler yok. Yani bu bir Dimension. Şimdi buna bir PK oluşturalım 

CREATE VIEW gold.dim_product AS
SELECT
	ROW_NUMBER() OVER(ORDER BY pn.prd_start_dt, pn.prd_key) AS product_key,
	pn.prd_id AS product_id,
	pn.prd_key AS product_number,
	pn.prd_nm AS product_name,
	pn.cat_id AS category_id,
	pc.cat AS category,
	pc.subcat AS subcategory,
	pc.maintenance,
	pn.prd_cost AS cost,
	pn.prd_line AS product_line,
	pn.prd_start_dt AS start_date
	FROM silver.crm_prd_info pn
	LEFT JOIN silver.erp_px_cat_g1v2 pc
	ON pn.cat_id = pc.id
	WHERE pn.prd_end_dt IS NULL;
-----------------------------------
--Building Fact Sales
--Burada bir Fact var, çünkü ID ler, tarihler ve ölçümlerden oluşna bir tabloya sahibiz.
--bu tabloda var olan ID ler yerine fact ve dimension ları 
--bağlamak kolay oldun siye oluşturduğumuz surrogate key leri kullanıcaz
CREATE VIEW gold.fact_sales AS
SELECT
sd.sls_ord_num AS order_number,
pr.product_key,
cus.customer_key,
sd.sls_order_dt AS order_date,
sd.sls_ship_dt as shipping_date,
sd.sls_due_dt AS due_date,
sd.sls_sales AS sales_amount,
sd.sls_quantity AS quantity,
sd.sls_price AS price
FROM silver.crm_sales_details sd
LEFT JOIN gold.dim_product pr
ON sd.sls_prd_key = pr.product_number
LEFT JOIN gold.dim_customer cus
ON sd.sls_cust_id = cus.customer_id;
--ID leri oluşturduğumuz Surrogate Key lerle değiştirmek Dimension lar ve Fact i birbirine bağlamayı kolyalaştırıcak.
