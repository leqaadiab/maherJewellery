class ApiPaths {
  //Auth
  static const String login = '/api/auth/login';
  static const String signUp = '/api/auth/signUp';
  static const String forgetPassword = '/api/auth/forgetPassword';
  static const String changePassword = '/api/auth/changePassword';
  static const String adminLogin = '/api/auth/adminLogin';
  static const String technicianLogin = '/api/auth/technicianLogin';
  static const String sendEmail = '/api/auth/sendEmail';

  //  Social
  static const String loginApple = '/api/auth/apple';
  static const String loginGoogle = '/api/auth/google';
  static const String loginFacebook = '/api/auth/facebook';
  static const String loginTwitter = '/api/auth/twitter';

  //  Users
  static const String users = '/api/users';
  static const String getProfile = '/api/users/getProfile';
  static const String updateMyProfile = '/api/users/updateMyProfile';
  static const String searchUsers = '/api/users/search';
  static const String findOneUser = '/api/users/findOne';
  static String userById(int id) => '/api/users/$id';

  // Categories
  static const String categoriesTree = '/api/categores/getTree';

  // Products
  static const String products = '/api/products'; // GET
  static String productById(int id) => '/api/products/$id'; // GET
  static String relatedProductsById(int id) =>
      '/api/products/relatedProducts/$id'; // GET

  // Search with pagination (POST with query ?limit=&page=)
  static const String productsSearch = '/api/products/search';
  static String topRatedProducts(int id) =>
      '/api/products/topRatedProducts/$id';

  // Reviews / comments

  static const String addComment = '/api/products/addComment';
  static String commentsByProduct(int productId) =>
      '/api/products/getComments/$productId'; // GET
  static String productComments(int productId) =>
      '/api/products/getComments/$productId';

  // Wishlist
  static const String wishlist = '/api/wishlist';
  static String wishlistById(int id) => '/api/wishlist/$id';
  static const String wishlistSearch = '/api/wishlist/search';
  static const String wishlistFindOne = '/api/wishlist/findOne';

  // ===== Cart (NEW) =====
  static const String cartItems = '/api/cartItems'; // GET, POST
  static String cartItemById(int id) => '/api/cartItems/$id'; // DELETE
  static const String carts = '/api/carts';
  static const String getMyCart = '/api/carts/getMyCart';

  static const String shippingMethods = '/api/shippingMethods';
  static const String cities = '/api/cities';
  static String paymentTypes(double amount) =>
      '/api/carts/getPaymentTypes/$amount';

  static String cartById(int id) => '/api/carts/$id';
  static const String createCheckout = '/api/carts/createCheckout';
  static String createGeideaCheckout = '/api/carts/createGeideaCheckout';
}
