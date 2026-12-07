// Cloud bridge: Raspberry Pi -> (HTTP) -> this server -> MongoDB Atlas -> (HTTP) -> rescuer app
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const { MongoClient } = require('mongodb');

const app = express();
app.use(cors());
app.use(express.json({ limit: '1mb' }));
const client = new MongoClient(process.env.MONGODB_URI);
let db;

// Pi uploads one reading or an array (it sends a backlog after an internet outage)
app.post('/api/telemetry', async (req, res) => {
  if (req.get('x-api-key') !== process.env.API_KEY) return res.sendStatus(401);
  const items = Array.isArray(req.body) ? req.body : [req.body];
  let count = 0;
  for (const d of items) {
    if (!d || !d.zone || !d.sensors) continue;
    const doc = { ...d, receivedAt: new Date() };
    await db.collection('latest').replaceOne({ _id: d.zone }, { ...doc, _id: d.zone }, { upsert: true });
    await db.collection('history').insertOne({ ...doc });
    count++;
  }
  res.json({ ok: true, count });
});

// Rescuer app reads the newest reading of every zone
app.get('/api/zones/latest', async (_req, res) => {
  res.json(await db.collection('latest').find().toArray());
});

client.connect().then(async () => {
  db = client.db('rescue');
  await db.collection('history').createIndex({ receivedAt: 1 }, { expireAfterSeconds: 60 * 60 * 24 * 30 });
  app.listen(process.env.PORT || 4000, () => console.log('Backend running on port', process.env.PORT || 4000));
}).catch((e) => { console.error('MongoDB connection failed:', e.message); process.exit(1); });
