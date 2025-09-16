# Projeto Lógico de Banco de Dados para E-commerce

## Descrição
Este projeto implementa o **modelo lógico de banco de dados** para um cenário de e-commerce. O esquema foi refinado para contemplar:

- **Clientes Pessoa Física (PF) e Pessoa Jurídica (PJ):** uma conta pode ser PF ou PJ, mas não ambos.
- **Múltiplos métodos de pagamento por cliente.**
- **Sistema de entregas** com status e código de rastreio.
- **Relacionamentos entre vendedores e fornecedores.**
- **Controle de estoque** por fornecedor e agregado por produto.

O projeto foi desenvolvido em **PostgreSQL** e inclui:
- Script SQL para criação das tabelas, constraints, índices e triggers.
- Inserção de dados de exemplo.
- Conjunto de queries SQL demonstrando SELECT, WHERE, GROUP BY, HAVING, ORDER BY e JOINS complexos.

---

## Estrutura do Banco de Dados

### Principais Tabelas
- **accounts:** informações básicas de contas (clientes, vendedores, fornecedores).
- **client_pf / client_pj:** especialização de clientes (PF ou PJ).
- **addresses:** múltiplos endereços por conta.
- **payment_methods:** múltiplos métodos de pagamento.
- **sellers / suppliers:** vendedores e fornecedores.
- **products:** catálogo de produtos.
- **product_suppliers:** relação M:N entre produtos e fornecedores, incluindo preço e estoque.
- **product_stock:** estoque agregado por produto (atualizado via trigger).
- **orders / order_items:** pedidos e itens de pedidos.
- **deliveries:** controle de entregas (status, rastreio, datas).
- **seller_supplier:** permite que um vendedor também seja fornecedor.

### Regras Importantes
- Uma conta pode ser **PF** ou **PJ**, mas não ambas (restrição garantida por `account_type` + tabelas específicas).
- Cada pedido está associado a um cliente (`account_id`), itens e, opcionalmente, a uma entrega.
- Estoques são mantidos por fornecedor, mas também agregados automaticamente por produto.
- Entregas possuem status pré-definidos: `pending`, `in_transit`, `delivered`, `returned`.

---

## Como Executar

1. Instale o **PostgreSQL** (versão >= 13 recomendada).
2. Clone este repositório:
   ```bash
   git clone https://github.com/SEU-USUARIO/ecommerce-sql.git
   cd ecommerce-sql
   ```
3. Execute o script SQL para criar o esquema e popular os dados de exemplo:
   ```bash
   psql -U seu_usuario -d seu_banco -f schema_ecommerce_full.sql
   ```

---

## Consultas SQL de Exemplo

### 1) Quantos pedidos foram feitos por cada cliente?
```sql
SELECT a.account_id, a.display_name, COUNT(o.order_id) AS total_orders
FROM accounts a
LEFT JOIN orders o ON o.account_id = a.account_id
GROUP BY a.account_id, a.display_name
ORDER BY total_orders DESC;
```

### 2) Total de cada pedido (atributo derivado)
```sql
SELECT o.order_id, SUM(oi.quantity * oi.unit_price) AS order_total
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id
HAVING SUM(oi.quantity * oi.unit_price) > 500;
```

### 3) Algum vendedor também é fornecedor?
```sql
SELECT s.seller_id, a.display_name, sup.supplier_name
FROM sellers s
JOIN accounts a ON a.account_id = s.account_id
JOIN seller_supplier ss ON ss.seller_id = s.seller_id
JOIN suppliers sup ON sup.supplier_id = ss.supplier_id;
```

### 4) Relação de produtos, fornecedores e estoques
```sql
SELECT p.name AS product, sup.supplier_name, ps.available_qty
FROM products p
JOIN product_suppliers ps ON ps.product_id = p.product_id
JOIN suppliers sup ON sup.supplier_id = ps.supplier_id;
```

### 5) Produtos com estoque total baixo
```sql
SELECT p.name, ps.total_qty
FROM product_stock ps
JOIN products p ON p.product_id = ps.product_id
WHERE ps.total_qty < 20;
```

---

## Tecnologias Utilizadas
- **PostgreSQL** (DDL, DML, Constraints, Joins, Triggers)
- **SQL ANSI padrão** para consultas

---

## Estrutura do Repositório
```
.
├── README.md              # Documentação do projeto
└── schema_ecommerce_full.sql   # Script SQL (DDL + dados + queries exemplo)
```
