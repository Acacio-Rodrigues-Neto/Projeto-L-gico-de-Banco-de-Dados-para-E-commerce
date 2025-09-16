-- logico_de_e-comerce.sql
-- Versão completa do script SQL para o projeto lógico de e-commerce (PostgreSQL)
-- Inclui DDL, constraints, triggers e inserts de exemplo.

BEGIN;

-- 1) TABELA DE CONTAS (clientes e vendedores usam a mesma conta)
CREATE TABLE accounts (
    account_id SERIAL PRIMARY KEY,
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    display_name VARCHAR(200),
    account_type CHAR(2) NOT NULL CHECK (account_type IN ('PF','PJ','SL')), 
        -- 'PF' = pessoa física, 'PJ' = pessoa jurídica, 'SL' = seller (vendedor)
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- 2) DETALHES PESSOA FISICA e PESSOA JURIDICA (1:1 opcionais)
CREATE TABLE client_pf (
    account_id INT PRIMARY KEY REFERENCES accounts(account_id) ON DELETE CASCADE,
    cpf CHAR(11) NOT NULL UNIQUE,
    full_name VARCHAR(200) NOT NULL,
    birth_date DATE,
    CHECK ((SELECT account_type FROM accounts WHERE account_id = client_pf.account_id) = 'PF')
);

CREATE TABLE client_pj (
    account_id INT PRIMARY KEY REFERENCES accounts(account_id) ON DELETE CASCADE,
    cnpj CHAR(14) NOT NULL UNIQUE,
    company_name VARCHAR(255) NOT NULL,
    trade_name VARCHAR(255),
    CHECK ((SELECT account_type FROM accounts WHERE account_id = client_pj.account_id) = 'PJ')
);

-- 3) ADDRESSES (múltiplos endereços por conta)
CREATE TABLE addresses (
    address_id SERIAL PRIMARY KEY,
    account_id INT NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
    street VARCHAR(255) NOT NULL,
    city VARCHAR(100) NOT NULL,
    state VARCHAR(50),
    zip_code VARCHAR(20),
    country VARCHAR(50) DEFAULT 'Brazil',
    is_default BOOLEAN DEFAULT FALSE
);

-- 4) PAYMENT METHODS (múltiplas formas de pagamento por conta)
CREATE TABLE payment_methods (
    payment_method_id SERIAL PRIMARY KEY,
    account_id INT NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
    method_type VARCHAR(50) NOT NULL, -- 'card', 'bank_transfer', 'boleto', 'pix', etc.
    provider VARCHAR(100),
    token VARCHAR(255), -- tokenizado
    active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- 5) SELLERS (vendedores) e FORNECEDORES (suppliers)
CREATE TABLE sellers (
    seller_id SERIAL PRIMARY KEY,
    account_id INT NOT NULL UNIQUE REFERENCES accounts(account_id) ON DELETE CASCADE,
    rating NUMERIC(3,2) DEFAULT 0 CHECK (rating >= 0 AND rating <= 5),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

CREATE TABLE suppliers (
    supplier_id SERIAL PRIMARY KEY,
    supplier_name VARCHAR(255) NOT NULL,
    contact_email VARCHAR(255),
    phone VARCHAR(30)
);

-- 6) PRODUCTS
CREATE TABLE products (
    product_id SERIAL PRIMARY KEY,
    sku VARCHAR(50) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    price NUMERIC(12,2) NOT NULL CHECK (price >= 0),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- 7) RELAÇÃO M:N ENTRE PRODUCTS E SUPPLIERS (fornecedores de produtos) e estoque por fornecedor
CREATE TABLE product_suppliers (
    product_id INT NOT NULL REFERENCES products(product_id) ON DELETE CASCADE,
    supplier_id INT NOT NULL REFERENCES suppliers(supplier_id) ON DELETE CASCADE,
    supplier_sku VARCHAR(100),
    supplier_price NUMERIC(12,2) CHECK (supplier_price >= 0),
    available_qty INT DEFAULT 0 CHECK (available_qty >= 0),
    PRIMARY KEY (product_id, supplier_id)
);

-- 8) STOCK AGREGADO (opcional: estoque total por produto)
CREATE TABLE product_stock (
    product_id INT PRIMARY KEY REFERENCES products(product_id) ON DELETE CASCADE,
    total_qty INT DEFAULT 0 CHECK (total_qty >= 0),
    last_updated TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- 9) ORDERS (pedidos)
CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    account_id INT NOT NULL REFERENCES accounts(account_id) ON DELETE RESTRICT,
    order_date TIMESTAMP WITH TIME ZONE DEFAULT now(),
    status VARCHAR(50) NOT NULL DEFAULT 'created', -- created, paid, shipped, delivered, cancelled
    payment_method_id INT REFERENCES payment_methods(payment_method_id),
    delivery_id INT, -- FK adicionada após criação de deliveries (veja abaixo)
    CHECK (status IN ('created','paid','shipped','delivered','cancelled'))
);

-- 10) ORDER_ITEMS
CREATE TABLE order_items (
    order_item_id SERIAL PRIMARY KEY,
    order_id INT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    product_id INT NOT NULL REFERENCES products(product_id),
    quantity INT NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12,2) NOT NULL CHECK (unit_price >= 0)
);

-- 11) DELIVERIES
CREATE TABLE deliveries (
    delivery_id SERIAL PRIMARY KEY,
    order_id INT UNIQUE, -- 1:1 com order (opcionalmente)
    courier VARCHAR(100),
    status VARCHAR(50) NOT NULL DEFAULT 'pending', -- pending, in_transit, delivered, returned
    tracking_code VARCHAR(100) UNIQUE,
    estimated_delivery_date DATE,
    delivered_at TIMESTAMP WITH TIME ZONE,
    CHECK (status IN ('pending','in_transit','delivered','returned'))
);

-- Atualiza FK em orders para referenciar deliveries.delivery_id
ALTER TABLE orders
    ADD CONSTRAINT fk_orders_deliveries FOREIGN KEY (delivery_id) REFERENCES deliveries(delivery_id) ON DELETE SET NULL;

-- 12) VENDEDOR PODE SER FORNECEDOR? (caso queiramos registrar se um seller também é supplier)
CREATE TABLE seller_supplier (
    seller_id INT REFERENCES sellers(seller_id) ON DELETE CASCADE,
    supplier_id INT REFERENCES suppliers(supplier_id) ON DELETE CASCADE,
    PRIMARY KEY (seller_id, supplier_id)
);

-- 13) Índices úteis
CREATE INDEX idx_orders_account ON orders(account_id);
CREATE INDEX idx_orderitems_order ON order_items(order_id);
CREATE INDEX idx_product_suppliers_supplier ON product_suppliers(supplier_id);

-- 14) Função/trigger para manter product_stock.total_qty coerente (simples exemplo)
-- Atualiza quantidade total ao inserir/atualizar product_suppliers.available_qty
CREATE OR REPLACE FUNCTION refresh_product_stock() RETURNS trigger AS $$
BEGIN
    UPDATE product_stock
    SET total_qty = (SELECT COALESCE(SUM(available_qty),0) FROM product_suppliers WHERE product_id = NEW.product_id),
        last_updated = now()
    WHERE product_id = NEW.product_id;
    IF NOT FOUND THEN
        INSERT INTO product_stock(product_id, total_qty, last_updated)
        VALUES (NEW.product_id, (SELECT COALESCE(SUM(available_qty),0) FROM product_suppliers WHERE product_id = NEW.product_id), now())
        ON CONFLICT (product_id) DO UPDATE SET total_qty = EXCLUDED.total_qty, last_updated = EXCLUDED.last_updated;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_refresh_product_stock
AFTER INSERT OR UPDATE OR DELETE ON product_suppliers
FOR EACH ROW EXECUTE FUNCTION refresh_product_stock();

-- 15) Inserção de dados de exemplo mínimos para testes
-- Accounts (clientes e vendedores)
INSERT INTO accounts (email,password_hash,display_name,account_type) VALUES
('joao.pf@example.com','$hash1','João Silva','PF'),
('empresaA@example.com','$hash2','Empresa A LTDA','PJ'),
('vendedor1@example.com','$hash3','Loja do Vendedor','SL'),
('maria.pf@example.com','$hash4','Maria Santos','PF'),
('fornecedor@example.com','$hash5','Fornecedor X','PJ');

-- Detalhes PF / PJ
INSERT INTO client_pf (account_id,cpf,full_name,birth_date)
VALUES
(1,'12345678901','João da Silva','1985-03-10'),
(4,'98765432100','Maria Santos','1992-07-20');

INSERT INTO client_pj (account_id,cnpj,company_name,trade_name)
VALUES
(2,'11222333000199','Empresa A LTDA','EmpA'),
(5,'99887766000155','Fornecedor X SA','ForX');

-- Sellers (vendedor 1)
INSERT INTO sellers (account_id,rating) VALUES (3,4.6);

-- Suppliers
INSERT INTO suppliers (supplier_name,contact_email,phone) VALUES
('Fornecedor X','contato@forx.com','+55-11-99999-0001'),
('Fornecedor Y','vendas@fory.com','+55-21-98888-0002');

-- Link seller also supplier? (exemplo: seller 3 is supplier 2)
-- Precisamos referenciar seller_id corretamente; assume seller_id = 1 (após insert)
INSERT INTO seller_supplier (seller_id,supplier_id) VALUES (1,2);

-- Products
INSERT INTO products (sku,name,description,price) VALUES
('SKU-100','Teclado Mecânico','Teclado mecânico RGB',299.90),
('SKU-200','Mouse Gamer','Mouse com DPI ajustável',149.50),
('SKU-300','Monitor 24"','Monitor FullHD 24 polegadas',899.00);

-- Product suppliers + estoque por fornecedor
INSERT INTO product_suppliers (product_id,supplier_id,supplier_sku,supplier_price,available_qty) VALUES
(1,1,'FX-100',250.00,50),
(2,1,'FX-200',120.00,30),
(3,2,'FY-300',700.00,10);

-- product_stock será atualizado por trigger

-- Payment methods
INSERT INTO payment_methods (account_id,method_type,provider,token,active) VALUES
(1,'card','VISA','tok_visa_1',TRUE),
(2,'bank_transfer','Banco A',NULL,TRUE),
(4,'pix','PIX Banco B',NULL,TRUE);

-- Addresses
INSERT INTO addresses (account_id,street,city,state,zip_code,is_default) VALUES
(1,'Rua A, 100','São Paulo','SP','01000-000',TRUE),
(2,'Av. B, 200','Campinas','SP','13000-000',TRUE),
(3,'Rua do Comércio, 50','Curitiba','PR','80000-000',TRUE);

-- Orders + items + deliveries
INSERT INTO orders (account_id,order_date,status,payment_method_id) VALUES
(1, now() - interval '10 days','delivered',1),
(1, now() - interval '2 days','paid',1),
(4, now() - interval '1 days','created',3);

INSERT INTO order_items (order_id,product_id,quantity,unit_price) VALUES
(1,1,1,299.90),
(1,2,1,149.50),
(2,3,1,899.00),
(3,2,2,149.50);

-- deliveries
INSERT INTO deliveries (order_id,courier,status,tracking_code,estimated_delivery_date,delivered_at) VALUES
(1,'Correios','delivered','BR123456789BR', (now()-interval '7 days')::date, now()-interval '7 days');

-- vincula delivery_id ao pedido (já suportado por FK orders.delivery_id)
UPDATE orders SET delivery_id = (SELECT delivery_id FROM deliveries WHERE order_id = orders.order_id) WHERE order_id IN (1);

