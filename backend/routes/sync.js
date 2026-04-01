const express = require('express');
const db = require('../db');
const authenticateToken = require('../middlewares/auth');
const router = express.Router();

router.use(authenticateToken);

// Push local changes to server (Conflict Resolution: Last Write Wins)
router.post('/push', async (req, res) => {
    const { customers, transactions } = req.body;
    const userId = req.user.id;

    try {
        await db.query('BEGIN'); // Start transaction

        // Upsert Customers
        for (const cust of customers) {
            await db.query(`
                INSERT INTO customers(id, user_id, name, phone, address, created_at, updated_at, deleted_at)
                VALUES($1, $2, $3, $4, $5, $6, $7, $8)
                ON CONFLICT (id) DO UPDATE 
                SET name = EXCLUDED.name, phone = EXCLUDED.phone, address = EXCLUDED.address, 
                    updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
                WHERE customers.updated_at < EXCLUDED.updated_at
            `, [cust.id, userId, cust.name, cust.phone, cust.address, cust.createdAt, cust.updatedAt, cust.deletedAt]);
        }

        // Upsert Transactions
        for (const txn of transactions) {
            await db.query(`
                INSERT INTO transactions(id, user_id, customer_id, type, amount, notes, date, created_at, updated_at, deleted_at)
                VALUES($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
                ON CONFLICT (id) DO UPDATE 
                SET amount = EXCLUDED.amount, type = EXCLUDED.type, notes = EXCLUDED.notes, date = EXCLUDED.date, 
                    updated_at = EXCLUDED.updated_at, deleted_at = EXCLUDED.deleted_at
                WHERE transactions.updated_at < EXCLUDED.updated_at
            `, [txn.id, userId, txn.customerId, txn.type, txn.amount, txn.notes, txn.date, txn.createdAt, txn.updatedAt, txn.deletedAt]);
        }

        await db.query('COMMIT');

        res.json({ success: true });
    } catch (error) {
        await db.query('ROLLBACK');
        console.error(error);
        res.status(500).json({ error: 'Sync Push Failed' });
    }
});

// Pull remote changes to local (Since last sync time)
router.get('/pull', async (req, res) => {
    let { since } = req.query;
    const userId = req.user.id;
    if (!since) since = new Date(0).toISOString();

    try {
        const customersRes = await db.query(
            'SELECT id, name, phone, address, created_at AS "createdAt", updated_at AS "updatedAt", deleted_at AS "deletedAt" FROM customers WHERE user_id = $1 AND updated_at > $2',
            [userId, since]
        );

        const transactionsRes = await db.query(
            'SELECT id, customer_id AS "customerId", type, amount, notes, date, created_at AS "createdAt", updated_at AS "updatedAt", deleted_at AS "deletedAt" FROM transactions WHERE user_id = $1 AND updated_at > $2',
            [userId, since]
        );

        res.json({
            customers: customersRes.rows,
            transactions: transactionsRes.rows,
            timestamp: new Date().toISOString()
        });
    } catch (error) {
        console.error(error);
        res.status(500).json({ error: 'Sync Pull Failed' });
    }
});

module.exports = router;
