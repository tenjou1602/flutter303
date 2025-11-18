import 'dart:async'; // For StreamSubscription
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- CART ITEM CLASS ---
class CartItem {
  final String id;
  final String name;
  final double price;
  int quantity;

  CartItem({
    required this.id,
    required this.name,
    required this.price,
    this.quantity = 1,
  });

  // Convert CartItem object to Map
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'price': price,
      'quantity': quantity,
    };
  }

  // Create CartItem from Map
  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      id: json['id'],
      name: json['name'],
      price: json['price'],
      quantity: json['quantity'],
    );
  }
}

// --- CART PROVIDER CLASS ---
class CartProvider with ChangeNotifier {
  // Items in cart
  List<CartItem> _items = [];

  // Firebase Auth and Firestore
  String? _userId;
  StreamSubscription<User?>? _authSubscription;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Constructor: initialize auth listener
  CartProvider() {
    print('CartProvider created.');
    _authSubscription = _auth.authStateChanges().listen((User? user) {
      if (user == null) {
        print('User logged out, clearing cart.');
        _userId = null;
        _items = [];
      } else {
        print('User logged in: ${user.uid}. Fetching cart...');
        _userId = user.uid;
        _fetchCart();
      }
      notifyListeners();
    });
  }

  // Optional: call this manually if needed
  void initializeAuthListener() {
    print('CartProvider auth listener initialized');
  }

  // --- GETTERS ---
  List<CartItem> get items => _items;

  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);

  double get totalPrice =>
      _items.fold(0.0, (sum, item) => sum + item.price * item.quantity);

  // ADDING THE MISSING GETTERS
  // 1. Subtotal Getter
  double get subtotal {
    return _items.fold(0.0, (total, cartItem) => total + (cartItem.price * cartItem.quantity));
  }

  // 2. VAT Getter (12% of subtotal)
  double get vat {
    return subtotal * 0.12;  // 12% VAT
  }

  // 3. Total Price with VAT (subtotal + VAT)
  double get totalPriceWithVat {
    return subtotal + vat;
  }

  // --- CART OPERATIONS ---
  void addItem(String id, String name, double price, int quantity) {
    // Check if the item is already in the cart
    var index = _items.indexWhere((item) => item.id == id);

    if (index != -1) {
      // If YES: Add the new quantity to the existing quantity
      _items[index].quantity += quantity;
    } else {
      // If NO: Add the item with the specified quantity
      _items.add(CartItem(
        id: id,
        name: name,
        price: price,
        quantity: quantity,
      ));
    }

    _saveCart(); // Save cart to Firestore
    notifyListeners(); // Notify listeners to rebuild UI
  }

  void removeItem(String id) {
    _items.removeWhere((item) => item.id == id);
    _saveCart();
    notifyListeners();
  }

  // --- FETCH CART FROM FIRESTORE ---
  Future<void> _fetchCart() async {
    if (_userId == null) return;

    try {
      final doc = await _firestore.collection('userCarts').doc(_userId).get();

      if (doc.exists && doc.data()!['cartItems'] != null) {
        final List<dynamic> cartData = doc.data()!['cartItems'];
        _items = cartData.map((item) => CartItem.fromJson(item)).toList();
        print('Cart fetched successfully: ${_items.length} items');
      } else {
        _items = [];
      }
    } catch (e) {
      print('Error fetching cart: $e');
      _items = [];
    }

    notifyListeners();
  }

  // --- SAVE CART TO FIRESTORE ---
  Future<void> _saveCart() async {
    if (_userId == null) return;

    try {
      final List<Map<String, dynamic>> cartData =
      _items.map((item) => item.toJson()).toList();

      await _firestore.collection('userCarts').doc(_userId).set({
        'cartItems': cartData,
      });

      print('Cart saved to Firestore');
    } catch (e) {
      print('Error saving cart: $e');
    }
  }

  // --- PLACE ORDER ---
  Future<void> placeOrder() async {
    if (_userId == null || _items.isEmpty) {
      throw Exception('Cart is empty or user is not logged in.');
    }

    try {
      final List<Map<String, dynamic>> cartData =
      _items.map((item) => item.toJson()).toList();

      final double total = totalPriceWithVat; // Using totalPriceWithVat for VAT-inclusive total
      final int count = itemCount;

      await _firestore.collection('orders').add({
        'userId': _userId,
        'items': cartData,
        'totalPrice': total,
        'itemCount': count,
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error placing order: $e');
      throw e;
    }
  }

  // --- CLEAR CART ---
  Future<void> clearCart() async {
    _items = [];

    if (_userId != null) {
      try {
        await _firestore.collection('userCarts').doc(_userId).set({
          'cartItems': [],
        });
        print('Firestore cart cleared.');
      } catch (e) {
        print('Error clearing Firestore cart: $e');
      }
    }

    notifyListeners();
  }

  // --- CLEANUP ---
  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
