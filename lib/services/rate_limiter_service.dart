import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Rate Limiter Service with Token Bucket Algorithm and Response Caching
/// 
/// This service provides:
/// - Token bucket rate limiting (15 requests/minute, conservative under 20 limit)
/// - LRU response cache with TTL (10 minutes, max 50 entries)
/// - Request deduplication for identical in-flight requests
/// - Exponential backoff for retries
class RateLimiterService {
  // Singleton instance
  static final RateLimiterService _instance = RateLimiterService._internal();
  factory RateLimiterService() => _instance;
  RateLimiterService._internal();

  // ===== TOKEN BUCKET CONFIGURATION =====
  static const int _maxTokens = 15;  // Max requests allowed (under 20 limit)
  static const Duration _refillInterval = Duration(seconds: 4);  // Refill 1 token every 4s
  
  int _availableTokens = _maxTokens;
  DateTime _lastRefillTime = DateTime.now();
  
  // ===== CACHE CONFIGURATION =====
  static const int _maxCacheEntries = 50;
  static const Duration _cacheTTL = Duration(minutes: 10);
  
  final LinkedHashMap<String, _CacheEntry> _cache = LinkedHashMap();
  
  // ===== REQUEST QUEUE =====
  final Queue<_QueuedRequest> _requestQueue = Queue();
  bool _isProcessingQueue = false;
  
  // ===== DEDUPLICATION =====
  final Map<String, Completer<String>> _inFlightRequests = {};
  
  // ===== STATISTICS =====
  int _cacheHits = 0;
  int _cacheMisses = 0;
  int _rateLimitHits = 0;
  
  /// Execute a request with rate limiting and caching
  /// 
  /// [request] - The async function to execute
  /// [cacheKey] - Key for caching (should be based on normalized prompt)
  /// [bypassCache] - If true, skip cache lookup (useful for crisis responses)
  Future<String> execute({
    required Future<String> Function() request,
    required String cacheKey,
    bool bypassCache = false,
  }) async {
    // 1. Check cache first (unless bypassed)
    if (!bypassCache) {
      final cached = _getFromCache(cacheKey);
      if (cached != null) {
        _cacheHits++;
        print('RateLimiter: Cache HIT for key: ${_truncateKey(cacheKey)}');
        return cached;
      }
      _cacheMisses++;
    }
    
    // 2. Check for duplicate in-flight request
    if (_inFlightRequests.containsKey(cacheKey)) {
      print('RateLimiter: Deduplicating request for key: ${_truncateKey(cacheKey)}');
      return _inFlightRequests[cacheKey]!.future;
    }
    
    // 3. Create completer for this request (for deduplication)
    final completer = Completer<String>();
    // Prevent unhandled exception if no one is waiting on this specific deduplication future
    completer.future.catchError((_) => "");
    _inFlightRequests[cacheKey] = completer;
    
    try {
      // 4. Wait for rate limit token
      await _acquireToken();
      
      // 5. Execute the request
      final result = await request();
      
      // 6. Cache the result
      _addToCache(cacheKey, result);
      
      completer.complete(result);
      return result;
      
    } catch (e) {
      completer.completeError(e);
      rethrow;
    } finally {
      _inFlightRequests.remove(cacheKey);
    }
  }
  
  /// Acquire a rate limit token (blocks if none available)
  Future<void> _acquireToken() async {
    _refillTokens();
    
    if (_availableTokens > 0) {
      _availableTokens--;
      print('RateLimiter: Token acquired (${_availableTokens} remaining)');
      return;
    }
    
    // No tokens available - queue this request
    _rateLimitHits++;
    print('RateLimiter: Rate limited! Queuing request... (hit #$_rateLimitHits)');
    
    final completer = Completer<void>();
    _requestQueue.add(_QueuedRequest(completer, DateTime.now()));
    
    // Start queue processor if not running
    _startQueueProcessor();
    
    // Wait for our turn
    await completer.future;
    _availableTokens--;
    print('RateLimiter: Token acquired from queue (${_availableTokens} remaining)');
  }
  
  /// Refill tokens based on elapsed time
  void _refillTokens() {
    final now = DateTime.now();
    final elapsed = now.difference(_lastRefillTime);
    
    // Calculate how many tokens to add (1 per refill interval)
    final tokensToAdd = elapsed.inMilliseconds ~/ _refillInterval.inMilliseconds;
    
    if (tokensToAdd > 0) {
      _availableTokens = (_availableTokens + tokensToAdd).clamp(0, _maxTokens);
      _lastRefillTime = now;
    }
  }
  
  /// Process queued requests
  void _startQueueProcessor() {
    if (_isProcessingQueue) return;
    _isProcessingQueue = true;
    
    Timer.periodic(_refillInterval, (timer) {
      _refillTokens();
      
      while (_availableTokens > 0 && _requestQueue.isNotEmpty) {
        final request = _requestQueue.removeFirst();
        
        // Skip if request has been waiting too long (2 minutes)
        if (DateTime.now().difference(request.queuedAt) > const Duration(minutes: 2)) {
          request.completer.completeError(TimeoutException('Request queued too long'));
          continue;
        }
        
        request.completer.complete();
      }
      
      if (_requestQueue.isEmpty) {
        timer.cancel();
        _isProcessingQueue = false;
      }
    });
  }
  
  /// Get value from cache if valid
  String? _getFromCache(String key) {
    final entry = _cache[key];
    if (entry == null) return null;
    
    // Check TTL
    if (DateTime.now().difference(entry.createdAt) > _cacheTTL) {
      _cache.remove(key);
      return null;
    }
    
    // Move to end (LRU update)
    _cache.remove(key);
    _cache[key] = entry;
    
    return entry.value;
  }
  
  /// Add value to cache
  void _addToCache(String key, String value) {
    // Evict oldest if at capacity
    while (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    
    _cache[key] = _CacheEntry(value, DateTime.now());
    print('RateLimiter: Cached response for key: ${_truncateKey(key)}');
  }
  
  /// Generate a cache key from prompt components
  /// 
  /// Normalizes the prompt to increase cache hit rate for similar conversations
  static String generateCacheKey({
    required String userMessage,
    required String strategy,
    String? userName,
    int? turnCount,
  }) {
    // Normalize: lowercase, trim, remove extra spaces
    final normalizedMessage = userMessage.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    
    // Create a composite key
    final keyComponents = [
      normalizedMessage,
      strategy,
      userName ?? 'friend',
      (turnCount ?? 0) > 1 ? 'ongoing' : 'greeting',  // Reduce variance
    ].join('|');
    
    // Hash for consistent length
    return md5.convert(utf8.encode(keyComponents)).toString();
  }
  
  /// Generate a simpler cache key for general responses
  static String generateSimpleCacheKey(String message) {
    final normalized = message.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    return md5.convert(utf8.encode(normalized)).toString();
  }
  
  /// Get cache statistics
  Map<String, dynamic> getStatistics() {
    return {
      'cacheHits': _cacheHits,
      'cacheMisses': _cacheMisses,
      'hitRate': _cacheMisses > 0 
          ? (_cacheHits / (_cacheHits + _cacheMisses) * 100).toStringAsFixed(1) 
          : '0.0',
      'cacheSize': _cache.length,
      'rateLimitHits': _rateLimitHits,
      'availableTokens': _availableTokens,
      'queuedRequests': _requestQueue.length,
    };
  }
  
  /// Clear the cache (useful for testing or memory management)
  void clearCache() {
    _cache.clear();
    print('RateLimiter: Cache cleared');
  }
  
  /// Reset rate limiter state
  void reset() {
    _availableTokens = _maxTokens;
    _lastRefillTime = DateTime.now();
    _requestQueue.clear();
    _inFlightRequests.clear();
    _cache.clear();
    _cacheHits = 0;
    _cacheMisses = 0;
    _rateLimitHits = 0;
    print('RateLimiter: Reset complete');
  }
  
  String _truncateKey(String key) {
    return key.length > 16 ? '${key.substring(0, 16)}...' : key;
  }
}

/// Cache entry with creation timestamp
class _CacheEntry {
  final String value;
  final DateTime createdAt;
  
  _CacheEntry(this.value, this.createdAt);
}

/// Queued request with timestamp
class _QueuedRequest {
  final Completer<void> completer;
  final DateTime queuedAt;
  
  _QueuedRequest(this.completer, this.queuedAt);
}
