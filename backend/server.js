const express = require('express');
const path = require('path');
const dotenv = require('dotenv');
const cors = require('cors');
const helmet = require('helmet');
const hpp = require('hpp');
const rateLimit = require('express-rate-limit');
const connectDB = require('./config/db');
// require('./cron'); // Initialize cron jobs (DISABLED: delayed logic removed)
const hashExistingPasswords = require('./scripts/hashPasswords');
const migrateJobAccess = require('./scripts/migrateJobAccess');

dotenv.config();

// Connect DB and then run migrations
connectDB().then(async () => {
    await hashExistingPasswords();
    await migrateJobAccess();
});

const app = express();
app.set('trust proxy', 1); // Required for rate limiting behind Render's reverse proxy

// Set security HTTP headers (disable CSP for Flutter Web compatibility)
app.use(helmet({
    contentSecurityPolicy: false,
    crossOriginEmbedderPolicy: false,
}));

// Allow camera & microphone feature policy across all browsers (Chrome, Edge, Safari)
app.use((req, res, next) => {
    res.setHeader('Permissions-Policy', 'camera=*, microphone=*');
    next();
});

// Enable CORS
app.use(cors());

// Body parser, reading data from body into req.body (allow up to 15mb for biometric camera frames)
app.use(express.json({ limit: '15mb' }));
app.use(express.urlencoded({ extended: true, limit: '15mb' }));

// Prevent parameter pollution
app.use(hpp());

// Rate limiting: 100 requests per 10 mins for all API routes
const limiter = rateLimit({
    max: 1000, // 1000 requests to accommodate Flutter app loading assets via API if any
    windowMs: 10 * 60 * 1000,
    message: 'Too many requests from this IP, please try again in 10 minutes!'
});
// API Router
const apiRouter = express.Router();
apiRouter.use(limiter);

apiRouter.use('/auth', require('./routes/auth'));
apiRouter.use('/jobs', require('./routes/jobs'));
apiRouter.use('/suppliers', require('./routes/suppliers'));
apiRouter.use('/item-database', require('./routes/itemDatabase'));
apiRouter.use('/companies', require('./routes/companies'));
apiRouter.use('/notifications', require('./routes/notifications'));
apiRouter.use('/parts', require('./routes/parts'));
apiRouter.use('/movements', require('./routes/movements'));
apiRouter.use('/dashboard', require('./routes/dashboard'));
apiRouter.use('/logistics', require('./routes/logistics'));
apiRouter.use('/binbox', require('./routes/binbox'));
apiRouter.use('/spare-suppliers', require('./routes/spareSuppliers'));
apiRouter.use('/customers', require('./routes/customers'));
apiRouter.use('/leads', require('./routes/leads'));

apiRouter.use('/master-data', require('./routes/masterData'));
apiRouter.use('/spares', require('./routes/spares'));
apiRouter.use('/raw-materials', require('./routes/rawMaterialRoutes'));
apiRouter.use('/estimates', require('./routes/estimates'));
apiRouter.use('/delivery-challans', require('./routes/deliveryChallans'));
apiRouter.use('/attendance', require('./routes/attendance'));
apiRouter.use('/payroll', require('./routes/payroll'));

// Mount on both /api and /api/edp for seamless backward and forward compatibility
app.use('/api', apiRouter);
app.use('/api/edp', apiRouter);

// Serve static files from the public folder (Flutter Web App)
app.use(express.static(path.join(__dirname, 'public'), {
    setHeaders: (res, filePath) => {
        // Prevent aggressive caching of HTML, service worker, and bootstrap files so updates load immediately
        if (filePath.endsWith('.html') ||
            filePath.endsWith('flutter_service_worker.js') ||
            filePath.endsWith('flutter_bootstrap.js') ||
            filePath.endsWith('version.json')) {
            res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
            res.setHeader('Pragma', 'no-cache');
            res.setHeader('Expires', '0');
        }
    }
}));

// Catch-all route to serve index.html for Flutter's web routing
app.use((req, res) => {
    res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
    res.setHeader('Pragma', 'no-cache');
    res.setHeader('Expires', '0');
    res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

const PORT = process.env.PORT || 5001;

app.listen(PORT, '0.0.0.0', () => console.log(`Server running on port ${PORT}`));
