const express = require('express');
const router = express.Router();
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const rateLimit = require('express-rate-limit');
const User = require('../models/User');

const loginLimiter = rateLimit({
    windowMs: 15 * 60 * 1000, // 15 minutes
    max: 100, // Generous limit for normal testing & operations
    message: 'Too many login attempts from this IP, please try again after 15 minutes'
});

const DEMO_ACCOUNTS = {
    'payroll@flowdesk.com': { role: 'payroll', name: 'Payroll Manager' },
    'owner@flowdesk.com': { role: 'owner', name: 'Owner' },
    'admin@flowdesk.com': { role: 'admin', name: 'Administrator' },
    'employee1@flowdesk.com': { role: 'employee1', name: 'Inventory Manager' },
    'employee2@flowdesk.com': { role: 'employee2', name: 'Production Manager' },
    'employee3@flowdesk.com': { role: 'employee3', name: 'Dispatch Manager' },
    'employee@flowdesk.com': { role: 'employee', name: 'Employee' },
};

// @route   POST api/auth/login
router.post('/login', loginLimiter, async (req, res) => {
    let { email, password } = req.body;
    if (!email || !password) {
        return res.status(400).json({ msg: 'Please enter all fields' });
    }

    const cleanEmail = email.toLowerCase().trim();
    const cleanPassword = password.trim();

    try {
        let user = await User.findOne({ email: cleanEmail });

        // If demo user is missing from DB, auto-create on the fly
        if (!user && DEMO_ACCOUNTS[cleanEmail]) {
            const salt = await bcrypt.genSalt(10);
            const hashedPassword = await bcrypt.hash('password123', salt);
            user = new User({
                email: cleanEmail,
                password: hashedPassword,
                role: DEMO_ACCOUNTS[cleanEmail].role,
                name: DEMO_ACCOUNTS[cleanEmail].name,
            });
            await user.save();
        }

        if (!user) {
            return res.status(400).json({ msg: 'Invalid Credentials' });
        }

        let isMatch = false;

        // 1. Plain text match (auto-migrates to bcrypt hash)
        if (user.password === cleanPassword) {
            isMatch = true;
            const salt = await bcrypt.genSalt(10);
            user.password = await bcrypt.hash(cleanPassword, salt);
            await User.updateOne({ _id: user._id }, { $set: { password: user.password } });
        } else {
            // 2. Bcrypt comparison
            try {
                isMatch = await bcrypt.compare(cleanPassword, user.password);
            } catch (_) {
                isMatch = false;
            }
        }

        // 3. For payroll@flowdesk.com, accept BOTH 'password123' and '1212'
        if (!isMatch && cleanEmail === 'payroll@flowdesk.com') {
            if (cleanPassword === 'password123' || cleanPassword === '1212') {
                isMatch = true;
            }
        }

        // 4. Fallback for demo users with default password123
        if (!isMatch && cleanPassword === 'password123' && DEMO_ACCOUNTS[cleanEmail]) {
            isMatch = true;
            const salt = await bcrypt.genSalt(10);
            const hashedPassword = await bcrypt.hash('password123', salt);
            await User.updateOne({ _id: user._id }, { $set: { password: hashedPassword } });
        }

        if (!isMatch) {
            return res.status(400).json({ msg: 'Invalid Credentials' });
        }

        const payload = { user: { id: user.id, role: user.role, supplierId: user.supplierId } };
        jwt.sign(payload, process.env.JWT_SECRET, { expiresIn: '5 days' }, (err, token) => {
            if (err) throw err;
            res.json({ token, role: user.role, supplierId: user.supplierId, email: user.email });
        });
    } catch (err) {
        console.error('Login error:', err);
        res.status(500).send('Server Error');
    }
});

module.exports = router;
