const express = require('express');
const cors = require('cors');
require('dotenv').config();

const authRoutes = require('./routes/auth');
const syncRoutes = require('./routes/sync');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors());
app.use(express.json());

// Load Routes
app.use('/api/auth', authRoutes);
app.use('/api/sync', syncRoutes);

app.get('/', (req, res) => {
  res.send('HisaabKitab Backend Running...');
});

app.listen(PORT, () => {
    console.log(`Server listening on port ${PORT}`);
});
