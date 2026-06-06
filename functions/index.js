/**
 * ManahSara Cloud Functions
 * Proactive Messaging & Notification Bridge
 * 
 * Endpoints:
 * - sendProactiveNotification: Send proactive message to user, mirror to chat
 * - bridgeCampaignNotification: Bridge Firebase campaign to chat
 * - processScheduledProactive: Scheduled function to evaluate users
 */

const admin = require('firebase-admin');
const { onRequest, onCall } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');

admin.initializeApp();

const db = admin.firestore();
const messaging = admin.messaging();

// Collection names
const USERS_COLLECTION = 'users';
const CONVERSATIONS_COLLECTION = 'conversations';
const MESSAGES_COLLECTION = 'messages';
const NOTIFICATIONS_LOG_COLLECTION = 'notifications_log';
const RATE_LIMITS_COLLECTION = 'rate_limits';

/**
 * Send Proactive Notification
 * Creates a message in chat and sends FCM push notification
 */
exports.sendProactiveNotification = onRequest(
  { cors: true, region: 'asia-south1' },
  async (req, res) => {
    try {
      // Validate request method
      if (req.method !== 'POST') {
        return res.status(405).send({ error: 'Method not allowed' });
      }

      // Extract and validate parameters
      const { uid, text, title, trigger, campaignId, priority = 'normal' } = req.body;

      if (!uid || !text) {
        return res.status(400).send({ error: 'Missing required parameters: uid, text' });
      }

      console.log(`Sending proactive notification to ${uid}: ${text.substring(0, 50)}...`);

      // 1. Get or create conversation
      const conversationId = await getOrCreateConversation(uid);

      // 2. Create message document
      const messageRef = db.collection(MESSAGES_COLLECTION).doc();
      const origin = campaignId ? 'campaign' : 'proactive';
      
      const messageData = {
        conversationId,
        text,
        sender: 'agent',
        origin,
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        isRead: false,
        meta: {
          notificationId: messageRef.id,
          campaignId: campaignId || null,
          trigger: trigger || 'cloudFunction',
          scheduledAt: admin.firestore.FieldValue.serverTimestamp(),
        },
      };

      await messageRef.set(messageData);

      // 3. Update conversation last message
      await db.collection(CONVERSATIONS_COLLECTION).doc(conversationId).update({
        lastMessage: text,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        messageCount: admin.firestore.FieldValue.increment(1),
      });

      // 4. Log notification
      await db.collection(NOTIFICATIONS_LOG_COLLECTION).add({
        uid,
        type: origin,
        trigger: trigger || 'cloudFunction',
        text,
        sentAt: admin.firestore.FieldValue.serverTimestamp(),
        delivered: false,
        campaignId: campaignId || null,
        dispatchedBy: 'cloudFunction',
        messageId: messageRef.id,
      });

      // 5. Get user's FCM tokens
      const userDoc = await db.collection(USERS_COLLECTION).doc(uid).get();
      if (!userDoc.exists) {
        return res.status(404).send({ error: 'User not found' });
      }

      const userData = userDoc.data();
      const tokens = userData.fcmTokens || [];
      
      // Handle legacy single token
      if (userData.fcmToken && !tokens.includes(userData.fcmToken)) {
        tokens.push(userData.fcmToken);
      }

      // 6. Send FCM notification if tokens exist
      let fcmResult = { successCount: 0, failureCount: 0 };
      if (tokens.length > 0) {
        const payload = {
          notification: {
            title: title || 'ManahSara 💙',
            body: text,
          },
          data: {
            conversationId,
            messageId: messageRef.id,
            origin,
            trigger: trigger || 'proactive',
          },
        };

        try {
          const response = await messaging.sendEachForMulticast({
            tokens,
            ...payload,
            android: { priority: priority === 'high' ? 'high' : 'normal' },
            apns: { 
              payload: { 
                aps: { 
                  sound: 'default',
                  badge: 1,
                },
              },
            },
          });
          
          fcmResult = {
            successCount: response.successCount,
            failureCount: response.failureCount,
          };

          // Update log with delivery status
          if (response.successCount > 0) {
            const logQuery = await db.collection(NOTIFICATIONS_LOG_COLLECTION)
              .where('messageId', '==', messageRef.id)
              .limit(1)
              .get();
            
            if (!logQuery.empty) {
              await logQuery.docs[0].ref.update({ delivered: true });
            }
          }

          // Clean up invalid tokens
          const invalidTokens = [];
          response.responses.forEach((resp, idx) => {
            if (!resp.success && resp.error?.code === 'messaging/invalid-registration-token') {
              invalidTokens.push(tokens[idx]);
            }
          });

          if (invalidTokens.length > 0) {
            await db.collection(USERS_COLLECTION).doc(uid).update({
              fcmTokens: admin.firestore.FieldValue.arrayRemove(...invalidTokens),
            });
          }
        } catch (fcmError) {
          console.error('FCM error:', fcmError);
        }
      }

      // 7. Update rate limits
      await updateRateLimits(uid, origin === 'campaign');

      console.log(`Proactive notification sent: messageId=${messageRef.id}, fcm=${fcmResult.successCount}/${tokens.length}`);

      return res.status(200).send({
        ok: true,
        messageId: messageRef.id,
        conversationId,
        fcmResult,
      });

    } catch (error) {
      console.error('Error sending proactive notification:', error);
      return res.status(500).send({ error: error.message });
    }
  }
);

/**
 * Bridge Campaign Notification
 * Mirrors Firebase Console campaign to chat
 */
exports.bridgeCampaignNotification = onRequest(
  { cors: true, region: 'asia-south1' },
  async (req, res) => {
    try {
      if (req.method !== 'POST') {
        return res.status(405).send({ error: 'Method not allowed' });
      }

      const { uid, campaignId, text, title } = req.body;

      if (!uid || !campaignId || !text) {
        return res.status(400).send({ error: 'Missing required parameters' });
      }

      // Delegate to sendProactiveNotification with campaign flag
      req.body.trigger = 'campaign';
      
      // Forward to the main function logic
      const conversationId = await getOrCreateConversation(uid);
      const messageRef = db.collection(MESSAGES_COLLECTION).doc();

      await messageRef.set({
        conversationId,
        text,
        sender: 'agent',
        origin: 'campaign',
        timestamp: admin.firestore.FieldValue.serverTimestamp(),
        isRead: false,
        meta: {
          notificationId: messageRef.id,
          campaignId,
          trigger: 'campaign',
        },
      });

      await db.collection(NOTIFICATIONS_LOG_COLLECTION).add({
        uid,
        type: 'campaign',
        trigger: 'campaign',
        text,
        sentAt: admin.firestore.FieldValue.serverTimestamp(),
        delivered: true, // Campaign was already delivered by FCM
        campaignId,
        dispatchedBy: 'campaign',
        messageId: messageRef.id,
      });

      return res.status(200).send({
        ok: true,
        messageId: messageRef.id,
        bridged: true,
      });

    } catch (error) {
      console.error('Error bridging campaign:', error);
      return res.status(500).send({ error: error.message });
    }
  }
);

/**
 * Scheduled Proactive Check
 * Runs periodically to evaluate users for proactive messages
 */
exports.processScheduledProactive = onSchedule(
  { 
    schedule: '0 9,20 * * *', // Run at 9 AM and 8 PM daily
    timeZone: 'Asia/Kolkata',
    region: 'asia-south1',
  },
  async (event) => {
    console.log('Starting scheduled proactive check');

    try {
      // Get users eligible for proactive messages
      const usersQuery = await db.collection(USERS_COLLECTION)
        .where('preferences.allowProactive', '==', true)
        .where('preferences.doNotDisturb', '==', false)
        .limit(100)
        .get();

      console.log(`Found ${usersQuery.size} eligible users`);

      let sent = 0;
      let skipped = 0;

      for (const userDoc of usersQuery.docs) {
        const uid = userDoc.id;
        const userData = userDoc.data();

        // Check rate limits
        const canSend = await checkRateLimits(uid);
        if (!canSend) {
          skipped++;
          continue;
        }

        // Check quiet hours
        const hour = new Date().getHours();
        const prefs = userData.preferences || {};
        const quietStart = prefs.quietHoursStart || 22;
        const quietEnd = prefs.quietHoursEnd || 8;
        
        if (isInQuietHours(hour, quietStart, quietEnd)) {
          skipped++;
          continue;
        }

        // Simple trigger: send casual check-in
        const messages = [
          'hey, just checking in 💙',
          'how\'s your day going?',
          'hope you\'re doing okay!',
        ];
        const text = messages[Math.floor(Math.random() * messages.length)];

        // Get conversation and send
        const conversationId = await getOrCreateConversation(uid);
        const messageRef = db.collection(MESSAGES_COLLECTION).doc();

        await messageRef.set({
          conversationId,
          text,
          sender: 'agent',
          origin: 'proactive',
          timestamp: admin.firestore.FieldValue.serverTimestamp(),
          isRead: false,
          meta: {
            trigger: 'scheduled',
          },
        });

        // Send FCM
        const tokens = userData.fcmTokens || [];
        if (tokens.length > 0) {
          try {
            await messaging.sendEachForMulticast({
              tokens,
              notification: {
                title: 'ManahSara 💙',
                body: text,
              },
              data: {
                conversationId,
                messageId: messageRef.id,
                origin: 'proactive',
              },
            });
          } catch (e) {
            console.log(`FCM failed for ${uid}:`, e.message);
          }
        }

        await updateRateLimits(uid, false);
        sent++;
      }

      console.log(`Scheduled proactive complete: sent=${sent}, skipped=${skipped}`);
    } catch (error) {
      console.error('Scheduled proactive error:', error);
    }
  }
);

// ============== HELPER FUNCTIONS ==============

async function getOrCreateConversation(uid) {
  const query = await db.collection(CONVERSATIONS_COLLECTION)
    .where('uid', '==', uid)
    .orderBy('updatedAt', 'desc')
    .limit(1)
    .get();

  if (!query.empty) {
    return query.docs[0].id;
  }

  // Create new conversation
  const convRef = db.collection(CONVERSATIONS_COLLECTION).doc();
  await convRef.set({
    uid,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    messageCount: 0,
  });

  return convRef.id;
}

async function checkRateLimits(uid) {
  const doc = await db.collection(RATE_LIMITS_COLLECTION).doc(uid).get();
  
  if (!doc.exists) return true;

  const data = doc.data();
  const lastProactive = data.lastProactiveAt?.toDate();
  
  if (!lastProactive) return true;

  const hoursSince = (Date.now() - lastProactive.getTime()) / (1000 * 60 * 60);
  return hoursSince >= 48; // 2 days
}

async function updateRateLimits(uid, isCampaign) {
  const now = admin.firestore.FieldValue.serverTimestamp();
  
  await db.collection(RATE_LIMITS_COLLECTION).doc(uid).set({
    lastProactiveAt: now,
    ...(isCampaign ? { lastCampaignAt: now } : {}),
  }, { merge: true });
}

function isInQuietHours(hour, start, end) {
  if (start > end) {
    return hour >= start || hour < end;
  }
  return hour >= start && hour < end;
}
