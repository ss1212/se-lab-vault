CREATE TABLE customers (
    id          integer PRIMARY KEY,
    name        text        NOT NULL,
    email       text        NOT NULL,
    country     text        NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE products (
    id     integer PRIMARY KEY,
    sku    text           NOT NULL UNIQUE,
    name   text           NOT NULL,
    price  numeric(10, 2) NOT NULL
);

CREATE TABLE orders (
    id           integer PRIMARY KEY,
    customer_id  integer     NOT NULL REFERENCES customers (id),
    product_id   integer     NOT NULL REFERENCES products (id),
    quantity     integer     NOT NULL,
    ordered_at   timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE customers IS 'People who place orders (lab sample data)';
COMMENT ON TABLE products  IS 'Items that can be ordered (lab sample data)';
COMMENT ON TABLE orders    IS 'One row per order line (lab sample data)';
COMMENT ON COLUMN customers.email   IS 'Contact email';
COMMENT ON COLUMN products.price    IS 'Unit price in USD';
COMMENT ON COLUMN orders.quantity   IS 'Number of units ordered';

INSERT INTO customers (id, name, email, country) VALUES
    (1, 'Ada Stone',    'ada@example.com',    'US'),
    (2, 'Ben Okafor',   'ben@example.com',    'NG'),
    (3, 'Chen Wei',     'chen@example.com',   'SG'),
    (4, 'Dana Roy',     'dana@example.com',   'CA'),
    (5, 'Eli Moreno',   'eli@example.com',    'ES'),
    (6, 'Fay Larsen',   'fay@example.com',    'NO');

INSERT INTO products (id, sku, name, price) VALUES
    (1, 'SKU-100', 'Notebook',        4.50),
    (2, 'SKU-200', 'Desk Lamp',      19.99),
    (3, 'SKU-300', 'Backpack',       39.00),
    (4, 'SKU-400', 'Water Bottle',    9.25);

INSERT INTO orders (id, customer_id, product_id, quantity) VALUES
    (1, 1, 1, 3),
    (2, 1, 2, 1),
    (3, 2, 3, 1),
    (4, 3, 4, 2),
    (5, 4, 1, 10),
    (6, 5, 2, 2),
    (7, 6, 3, 1),
    (8, 3, 1, 5);
