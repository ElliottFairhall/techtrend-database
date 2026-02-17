-- Product Table
CREATE TABLE product (
    product_id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    category VARCHAR(255) NOT NULL,
    stock_level INTEGER NOT NULL,
    reorder_level INTEGER NOT NULL,
    price DECIMAL(10, 2) NOT NULL,
    cost_price DECIMAL(10, 2) NOT NULL,
    warranty_period INTEGER NOT NULL,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Customer Table
CREATE TABLE customer (
    customer_id SERIAL PRIMARY KEY,
    name VARCHAR(255),
    email VARCHAR(255) UNIQUE,
    phone VARCHAR(255),
    address_street VARCHAR(255),
    address_city VARCHAR(255),
    address_county VARCHAR(255),
    address_postcode VARCHAR(255),
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Geography Table
CREATE TABLE geography (
    geography_id SERIAL PRIMARY KEY,
    city_name VARCHAR(255) NOT NULL,
    state_name VARCHAR(255) NOT NULL,
    country_name VARCHAR(255) NOT NULL
);

-- Store Table
CREATE TABLE store (
    store_id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    manager_name VARCHAR(255) NOT NULL,
    opening_hours TIME NOT NULL,
    closing_hours TIME NOT NULL,
    geography_id INTEGER NOT NULL,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (geography_id) REFERENCES geography (geography_id)
);

-- Staff Table
CREATE TABLE staff (
    staff_id SERIAL PRIMARY KEY,
    staff_first_name VARCHAR(255) NOT NULL,
    staff_middle_name VARCHAR(255),
    staff_last_name VARCHAR(255) NOT NULL,
    position_title VARCHAR(255) NOT NULL,
    manager_id INTEGER,
    payroll_number INTEGER,
    contact_preference VARCHAR(255) NOT NULL,
    store_id INTEGER NOT NULL,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (manager_id) REFERENCES staff (staff_id),
    FOREIGN KEY (store_id) REFERENCES store (store_id)
);

-- Timesheet Table
CREATE TABLE timesheet (
    timesheet_id SERIAL PRIMARY KEY,
    staff_id INTEGER NOT NULL,
    clock_in TIMESTAMP DEFAULT NOW() NOT NULL,
    clock_out TIMESTAMP DEFAULT NOW() NOT NULL,
    pay_rate DECIMAL(10, 2) NOT NULL,
    payroll_cost DECIMAL(10, 2) NOT NULL,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (staff_id) REFERENCES staff (staff_id)
);

-- Purchase Table
CREATE TABLE purchase (
    purchase_id SERIAL PRIMARY KEY,
    date DATE NOT NULL DEFAULT CURRENT_DATE,
    total_amount DECIMAL(10, 2) NOT NULL,
    discount_amount DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    vat_amount DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    payment_method VARCHAR(255) NOT NULL,
    online_order_flag BOOLEAN NOT NULL DEFAULT FALSE,
    customer_id INTEGER NOT NULL,
    store_id INTEGER NOT NULL,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (customer_id) REFERENCES customer (customer_id),
    FOREIGN KEY (store_id) REFERENCES store (store_id)
);

-- Purchase Item Table
CREATE TABLE purchase_item (
    purchase_item_id SERIAL PRIMARY KEY,
    quantity INTEGER NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    purchase_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    FOREIGN KEY (purchase_id) REFERENCES purchase (purchase_id),
    FOREIGN KEY (product_id) REFERENCES product (product_id)
);

-- Communication Table
CREATE TABLE communication (
    communication_id SERIAL PRIMARY KEY,
    datetime TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    type VARCHAR(255) NOT NULL,
    content TEXT NOT NULL,
    customer_id INTEGER NOT NULL,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (customer_id) REFERENCES customer (customer_id)
);

-- Loyalty Program Table
CREATE TABLE loyalty_program (
    loyalty_program_id SERIAL PRIMARY KEY,
    date DATE NOT NULL DEFAULT CURRENT_DATE,
    points INTEGER NOT NULL,
    type VARCHAR(255) NOT NULL,
    purchase_id INTEGER NOT NULL,
    customer_id INTEGER NOT NULL,
    store_id INTEGER NOT NULL,
    staff_id INTEGER,
    created_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (purchase_id) REFERENCES purchase (purchase_id),
    FOREIGN KEY (customer_id) REFERENCES customer (customer_id),
    FOREIGN KEY (store_id) REFERENCES store (store_id),
    FOREIGN KEY (staff_id) REFERENCES staff (staff_id)
);
