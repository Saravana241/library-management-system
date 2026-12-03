-- ============================================================
-- Library Management System
-- MySQL 8.0+
-- Complete schema, sample data, stored procedures, and reports
-- ============================================================

-- Create a dedicated database.
CREATE DATABASE IF NOT EXISTS library_management
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE library_management;

-- NOTE:
-- This script is designed to be safe to re-run for an existing
-- database: it does not drop existing tables or data.
-- For a completely fresh database, run it in an empty schema.

-- ============================================================
-- 1. MASTER TABLES
-- ============================================================

CREATE TABLE IF NOT EXISTS users (
    user_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE,
    phone VARCHAR(25),
    address VARCHAR(255),
    registered_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    member_status ENUM('ACTIVE', 'INACTIVE', 'SUSPENDED')
        NOT NULL DEFAULT 'ACTIVE',
    CONSTRAINT chk_users_name CHECK (CHAR_LENGTH(TRIM(full_name)) > 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS authors (
    author_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    author_name VARCHAR(150) NOT NULL,
    biography TEXT,
    UNIQUE KEY uq_authors_name (author_name)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS categories (
    category_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL,
    description VARCHAR(255),
    UNIQUE KEY uq_categories_name (category_name)
) ENGINE=InnoDB;

-- A book may have more than one author, so authors and books
-- are connected through the many-to-many book_authors table.
CREATE TABLE IF NOT EXISTS books (
    book_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    isbn VARCHAR(20) UNIQUE,
    title VARCHAR(200) NOT NULL,
    category_id BIGINT UNSIGNED,
    publisher VARCHAR(150),
    publication_year SMALLINT UNSIGNED,
    language VARCHAR(50) NOT NULL DEFAULT 'English',
    description TEXT,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_books_category
        FOREIGN KEY (category_id) REFERENCES categories(category_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    KEY idx_books_title (title),
    KEY idx_books_category (category_id),
    CONSTRAINT chk_books_publication_year
        CHECK (publication_year IS NULL OR publication_year BETWEEN 1000 AND 9999)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS book_authors (
    book_id BIGINT UNSIGNED NOT NULL,
    author_id BIGINT UNSIGNED NOT NULL,
    PRIMARY KEY (book_id, author_id),
    CONSTRAINT fk_book_authors_book
        FOREIGN KEY (book_id) REFERENCES books(book_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_book_authors_author
        FOREIGN KEY (author_id) REFERENCES authors(author_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    KEY idx_book_authors_author (author_id)
) ENGINE=InnoDB;

-- Each physical copy has its own barcode and availability status.
-- This avoids inaccurate stock counts when individual copies are borrowed.
CREATE TABLE IF NOT EXISTS book_copies (
    copy_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    book_id BIGINT UNSIGNED NOT NULL,
    barcode VARCHAR(50) NOT NULL UNIQUE,
    acquired_at DATE,
    copy_status ENUM('AVAILABLE', 'ISSUED', 'LOST', 'DAMAGED')
        NOT NULL DEFAULT 'AVAILABLE',
    CONSTRAINT fk_book_copies_book
        FOREIGN KEY (book_id) REFERENCES books(book_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    KEY idx_book_copies_book_status (book_id, copy_status)
) ENGINE=InnoDB;

-- ============================================================
-- 2. TRANSACTION TABLE
-- ============================================================

CREATE TABLE IF NOT EXISTS book_transactions (
    transaction_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    copy_id BIGINT UNSIGNED NOT NULL,
    issue_date DATE NOT NULL,
    due_date DATE NOT NULL,
    return_date DATE NULL,
    transaction_status ENUM('ISSUED', 'RETURNED')
        NOT NULL DEFAULT 'ISSUED',
    fine_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    notes VARCHAR(500),
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_transactions_user
        FOREIGN KEY (user_id) REFERENCES users(user_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transactions_copy
        FOREIGN KEY (copy_id) REFERENCES book_copies(copy_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT chk_transaction_dates
        CHECK (due_date >= issue_date),
    CONSTRAINT chk_transaction_return_date
        CHECK (return_date IS NULL OR return_date >= issue_date),
    CONSTRAINT chk_transaction_fine
        CHECK (fine_amount >= 0),

    KEY idx_transactions_user_date (user_id, issue_date),
    KEY idx_transactions_copy_status (copy_id, transaction_status),
    KEY idx_transactions_status_due (transaction_status, due_date)
) ENGINE=InnoDB;

-- Prevent more than one currently-issued transaction for the same copy.
-- MySQL permits multiple NULL values in a UNIQUE index.
ALTER TABLE book_transactions
    ADD COLUMN IF NOT EXISTS active_copy_id BIGINT UNSIGNED
        GENERATED ALWAYS AS (
            CASE WHEN transaction_status = 'ISSUED' THEN copy_id ELSE NULL END
        ) STORED;

-- This index is created separately so a re-run can be handled manually
-- if the index already exists on an older MySQL version.
-- If it already exists, MySQL may report a duplicate-key-name error.
-- Check SHOW INDEX FROM book_transactions before running this line again.
CREATE UNIQUE INDEX uq_one_active_loan_per_copy
    ON book_transactions(active_copy_id);

-- ============================================================
-- 3. SAMPLE DATA
-- ============================================================

INSERT IGNORE INTO users (full_name, email, phone, address)
VALUES
('Arun Kumar', 'arun@example.com', '9876543210', 'Chennai, Tamil Nadu'),
('Priya Devi', 'priya@example.com', '9876543211', 'Trichy, Tamil Nadu'),
('Karthik Raj', 'karthik@example.com', '9876543212', 'Madurai, Tamil Nadu');

INSERT IGNORE INTO authors (author_name, biography)
VALUES
('R. K. Narayan', 'Indian writer known for works set in Malgudi.'),
('Chetan Bhagat', 'Indian author and columnist.'),
('A. P. J. Abdul Kalam', 'Indian aerospace scientist and former President of India.');

INSERT IGNORE INTO categories (category_name, description)
VALUES
('Fiction', 'Fiction and novels'),
('Biography', 'Biographies and autobiographies'),
('Technology', 'Computing and technology');

INSERT IGNORE INTO books
(isbn, title, category_id, publisher, publication_year, language, description)
VALUES
('9788185986173', 'Malgudi Days',
 (SELECT category_id FROM categories WHERE category_name = 'Fiction'),
 'Indian Thought Publications', 1943, 'English', 'Collection of short stories.'),
('9788129135728', 'Five Point Someone',
 (SELECT category_id FROM categories WHERE category_name = 'Fiction'),
 'Rupa Publications', 2004, 'English', 'A novel set in an engineering college.'),
('9788173711466', 'Wings of Fire',
 (SELECT category_id FROM categories WHERE category_name = 'Biography'),
 'Universities Press', 1999, 'English', 'An autobiography of A. P. J. Abdul Kalam.');

INSERT IGNORE INTO book_authors (book_id, author_id)
SELECT b.book_id, a.author_id
FROM books b
JOIN authors a ON
    (b.title = 'Malgudi Days' AND a.author_name = 'R. K. Narayan')
 OR (b.title = 'Five Point Someone' AND a.author_name = 'Chetan Bhagat')
 OR (b.title = 'Wings of Fire' AND a.author_name = 'A. P. J. Abdul Kalam');

INSERT IGNORE INTO book_copies (book_id, barcode, acquired_at)
SELECT book_id, 'MAL-001', '2025-01-10' FROM books WHERE title = 'Malgudi Days';
INSERT IGNORE INTO book_copies (book_id, barcode, acquired_at)
SELECT book_id, 'MAL-002', '2025-01-10' FROM books WHERE title = 'Malgudi Days';
INSERT IGNORE INTO book_copies (book_id, barcode, acquired_at)
SELECT book_id, 'FPS-001', '2025-01-10' FROM books WHERE title = 'Five Point Someone';
INSERT IGNORE INTO book_copies (book_id, barcode, acquired_at)
SELECT book_id, 'WOF-001', '2025-01-10' FROM books WHERE title = 'Wings of Fire';
INSERT IGNORE INTO book_copies (book_id, barcode, acquired_at)
SELECT book_id, 'WOF-002', '2025-01-10' FROM books WHERE title = 'Wings of Fire';

-- ============================================================
-- 4. STORED PROCEDURES: ISSUE AND RETURN
-- ============================================================

DELIMITER $$

DROP PROCEDURE IF EXISTS issue_book$$
CREATE PROCEDURE issue_book(
    IN p_user_id BIGINT UNSIGNED,
    IN p_copy_id BIGINT UNSIGNED,
    IN p_loan_days INT
)
BEGIN
    DECLARE v_user_status VARCHAR(20);
    DECLARE v_copy_status VARCHAR(20);
    DECLARE v_transaction_id BIGINT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_loan_days IS NULL OR p_loan_days <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Loan days must be greater than zero';
    END IF;

    START TRANSACTION;

    SELECT member_status
      INTO v_user_status
      FROM users
     WHERE user_id = p_user_id
     FOR UPDATE;

    IF v_user_status IS NULL OR v_user_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'User does not exist or is not active';
    END IF;

    SELECT copy_status
      INTO v_copy_status
      FROM book_copies
     WHERE copy_id = p_copy_id
     FOR UPDATE;

    IF v_copy_status IS NULL OR v_copy_status <> 'AVAILABLE' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Book copy does not exist or is not available';
    END IF;

    UPDATE book_copies
       SET copy_status = 'ISSUED'
     WHERE copy_id = p_copy_id;

    INSERT INTO book_transactions
        (user_id, copy_id, issue_date, due_date, transaction_status)
    VALUES
        (p_user_id, p_copy_id, CURRENT_DATE,
         DATE_ADD(CURRENT_DATE, INTERVAL p_loan_days DAY), 'ISSUED');

    SET v_transaction_id = LAST_INSERT_ID();

    COMMIT;

    SELECT v_transaction_id AS transaction_id,
           'Book issued successfully' AS message;
END$$

DROP PROCEDURE IF EXISTS return_book$$
CREATE PROCEDURE return_book(
    IN p_transaction_id BIGINT UNSIGNED,
    IN p_daily_fine DECIMAL(10,2)
)
BEGIN
    DECLARE v_copy_id BIGINT UNSIGNED;
    DECLARE v_due_date DATE;
    DECLARE v_status VARCHAR(20);
    DECLARE v_fine DECIMAL(10,2) DEFAULT 0.00;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_daily_fine IS NULL OR p_daily_fine < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Daily fine cannot be negative';
    END IF;

    START TRANSACTION;

    SELECT copy_id, due_date, transaction_status
      INTO v_copy_id, v_due_date, v_status
      FROM book_transactions
     WHERE transaction_id = p_transaction_id
     FOR UPDATE;

    IF v_status IS NULL OR v_status <> 'ISSUED' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Transaction does not exist or is already returned';
    END IF;

    SET v_fine =
        GREATEST(DATEDIFF(CURRENT_DATE, v_due_date), 0) * p_daily_fine;

    UPDATE book_transactions
       SET transaction_status = 'RETURNED',
           return_date = CURRENT_DATE,
           fine_amount = v_fine
     WHERE transaction_id = p_transaction_id;

    UPDATE book_copies
       SET copy_status = 'AVAILABLE'
     WHERE copy_id = v_copy_id
       AND copy_status = 'ISSUED';

    COMMIT;

    SELECT p_transaction_id AS transaction_id,
           v_fine AS fine_amount,
           'Book returned successfully' AS message;
END$$

DELIMITER ;

-- ============================================================
-- 5. USEFUL QUERIES / REPORTS
-- ============================================================

-- A. List all books, authors, categories, and copy availability.
SELECT
    b.book_id,
    b.title,
    b.isbn,
    GROUP_CONCAT(DISTINCT a.author_name ORDER BY a.author_name SEPARATOR ', ') AS authors,
    c.category_name,
    COUNT(DISTINCT bc.copy_id) AS total_copies,
    COUNT(DISTINCT CASE WHEN bc.copy_status = 'AVAILABLE' THEN bc.copy_id END)
        AS available_copies
FROM books b
LEFT JOIN categories c ON c.category_id = b.category_id
LEFT JOIN book_authors ba ON ba.book_id = b.book_id
LEFT JOIN authors a ON a.author_id = ba.author_id
LEFT JOIN book_copies bc ON bc.book_id = b.book_id
GROUP BY b.book_id, b.title, b.isbn, c.category_name
ORDER BY b.title;

-- B. Search books by title.
SELECT book_id, title, isbn
FROM books
WHERE title LIKE '%Wings%';

-- C. Show all currently-issued books with member details.
SELECT
    bt.transaction_id,
    u.user_id,
    u.full_name,
    u.email,
    b.title,
    bc.barcode,
    bt.issue_date,
    bt.due_date
FROM book_transactions bt
JOIN users u ON u.user_id = bt.user_id
JOIN book_copies bc ON bc.copy_id = bt.copy_id
JOIN books b ON b.book_id = bc.book_id
WHERE bt.transaction_status = 'ISSUED'
ORDER BY bt.due_date;

-- D. Find overdue books.
SELECT
    bt.transaction_id,
    u.full_name,
    b.title,
    bc.barcode,
    bt.due_date,
    DATEDIFF(CURRENT_DATE, bt.due_date) AS overdue_days
FROM book_transactions bt
JOIN users u ON u.user_id = bt.user_id
JOIN book_copies bc ON bc.copy_id = bt.copy_id
JOIN books b ON b.book_id = bc.book_id
WHERE bt.transaction_status = 'ISSUED'
  AND bt.due_date < CURRENT_DATE
ORDER BY bt.due_date;

-- E. Borrowing history for one user (replace 1 with a user_id).
SELECT
    bt.transaction_id,
    b.title,
    bc.barcode,
    bt.issue_date,
    bt.due_date,
    bt.return_date,
    bt.transaction_status,
    bt.fine_amount
FROM book_transactions bt
JOIN book_copies bc ON bc.copy_id = bt.copy_id
JOIN books b ON b.book_id = bc.book_id
WHERE bt.user_id = 1
ORDER BY bt.issue_date DESC;

-- F. Most borrowed books.
SELECT
    b.book_id,
    b.title,
    COUNT(bt.transaction_id) AS times_borrowed
FROM books b
JOIN book_copies bc ON bc.book_id = b.book_id
JOIN book_transactions bt ON bt.copy_id = bc.copy_id
GROUP BY b.book_id, b.title
ORDER BY times_borrowed DESC, b.title;

-- G. Members who have never borrowed a book.
SELECT u.user_id, u.full_name, u.email
FROM users u
LEFT JOIN book_transactions bt ON bt.user_id = u.user_id
WHERE bt.transaction_id IS NULL;

-- H. Total number of currently-issued loans per member.
SELECT
    u.user_id,
    u.full_name,
    COUNT(bt.transaction_id) AS currently_issued
FROM users u
LEFT JOIN book_transactions bt
    ON bt.user_id = u.user_id
   AND bt.transaction_status = 'ISSUED'
GROUP BY u.user_id, u.full_name
ORDER BY currently_issued DESC;

-- I. Total fines recorded per member.
SELECT
    u.user_id,
    u.full_name,
    SUM(bt.fine_amount) AS total_fines
FROM users u
LEFT JOIN book_transactions bt ON bt.user_id = u.user_id
GROUP BY u.user_id, u.full_name
ORDER BY total_fines DESC;

-- ============================================================
-- 6. EXAMPLE ISSUE / RETURN CALLS
-- ============================================================

-- Check sample IDs and copy availability first:
-- SELECT * FROM users;
-- SELECT * FROM book_copies;

-- Issue copy_id 1 to user_id 1 for 14 days:
-- CALL issue_book(1, 1, 14);

-- Find the new transaction ID:
-- SELECT * FROM book_transactions ORDER BY transaction_id DESC;

-- Return transaction_id 1 with a fine of 5.00 per overdue day:
-- CALL return_book(1, 5.00);

-- ============================================================
-- 7. USEFUL ADMIN CHECKS
-- ============================================================

-- Inspect table relationships and indexes:
-- SHOW TABLES;
-- SHOW CREATE TABLE book_transactions;
-- SHOW INDEX FROM book_transactions;

-- Check copy status:
-- SELECT copy_status, COUNT(*) AS copies
-- FROM book_copies
-- GROUP BY copy_status;

-- End of Library Management System SQL script.
