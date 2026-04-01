const express = require('express');
const jwt = require('jsonwebtoken');
const db = require('../db');
const router = express.Router();

router.post('/login', async (req, res) => {
    const { phone } = req.body;
    if (!phone) {
        return res.status(400).json({ error: 'Phone number is required' });
    }

    try {
        // In a real app we would send OTP here.
        // For simplicity we simulate it or treat phone login directly.
        let userResult = await db.query('SELECT id, phone FROM users WHERE phone = $1', [phone]);
        
        let user;
        if (userResult.rows.length === 0) {
            // New user, register them
            userResult = await db.query('INSERT INTO users(phone) VALUES($1) RETURNING id, phone', [phone]);
        }
        user = userResult.rows[0];

        // Generate Token
        const token = jwt.sign({ id: user.id, phone: user.phone }, process.env.JWT_SECRET || 'super_secret', { expiresIn: '30d' });

        res.json({ token, user });
    } catch (err) {
        console.error(err);
        res.status(500).json({ error: 'Internal server error' });
    }
});

module.exports = router;
