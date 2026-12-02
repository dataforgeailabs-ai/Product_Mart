// APK download URL — update this single constant for new releases
export const APK_DOWNLOAD_URL =
  'https://github.com/dataforgeailabs-ai/Product_Mart/releases/download/v1.0.0-beta.5/app-release.apk';

export const APK_VERSION = 'v1.0.0 Beta 5';
export const APK_SIZE = '51.8 MB';
export const APK_RELEASE_DATE = 'December 2026';

export const GITHUB_REPO_URL =
  'https://github.com/dataforgeailabs-ai/Product_Mart';

export const NAV_LINKS = [
  { label: 'Home', href: '#home' },
  { label: 'For Visitors', href: '#visiting-vattavada' },
  { label: 'How It Works', href: '#how-it-works' },
  { label: 'Contact', href: '#contact' },
];

export const FEATURES = [
  {
    id: 'marketplace',
    icon: 'ShoppingBag',
    title: 'Product Marketplace',
    description:
      'Discover available groceries and everyday essentials from participating shops in and around Vattavada.',
    highlights: ['Browse available products', 'Explore participating shops', 'Manage your cart'],
  },
  {
    id: 'food',
    icon: 'UtensilsCrossed',
    title: 'Food Ordering',
    description:
      'Explore available food from participating businesses, check what is listed, and place orders through the app.',
    highlights: ['Browse available food', 'Check listed products', 'Order through the app'],
  },
  {
    id: 'cart',
    icon: 'CreditCard',
    title: 'Unified Cart & Checkout',
    description:
      'Add available products to your cart and follow the checkout options presented in the app.',
    highlights: ['Unified cart', 'Seamless checkout', 'Razorpay payments'],
  },
  {
    id: 'restaurant',
    icon: 'Store',
    title: 'Restaurant Management',
    description:
      'Apply to become a restaurant partner. Manage your food menu, control item availability, and update food images and details from your dashboard.',
    highlights: ['Partner application', 'Menu management', 'Availability control'],
  },
  {
    id: 'orders',
    icon: 'ClipboardList',
    title: 'Order Management',
    description:
      'Review your order details and status in the app after placing an order.',
    highlights: ['Order tracking', 'Order details', 'Delivery support'],
  },
  {
    id: 'roles',
    icon: 'Users',
    title: 'Role-Based Dashboards',
    description:
      'The MistyGo app connects visitors with products listed by participating businesses.',
    highlights: ['Super Admin & Admin', 'Hotel / Resort', 'Restaurant & Delivery'],
  },
];

export const HOW_IT_WORKS = [
  {
    step: 1,
    icon: 'Download',
    title: 'Get the App',
    description: 'Download and install the MistyGo Android app for your visit.',
  },
  {
    step: 2,
    icon: 'UserPlus',
    title: 'Open MistyGo',
    description: 'Open the app and explore the shopping options available to you.',
  },
  {
    step: 3,
    icon: 'Search',
    title: 'Browse Products',
    description: 'Discover groceries, food and essentials listed by participating businesses.',
  },
  {
    step: 4,
    icon: 'PackageCheck',
    title: 'Place an Order',
    description: 'Choose available products and follow the order instructions shown in the app.',
  },
];

export const USER_TYPES = [
  {
    icon: 'Luggage',
    title: 'Tourists & Travellers',
    color: 'bg-red-50 border-red-100',
    iconColor: 'text-brand-primary',
    description:
      'Visiting Vattavada and need groceries, food or everyday essentials? Explore products listed by participating nearby businesses.',
    benefits: ['Browse available products', 'Order everyday essentials', 'Spend more time exploring'],
  },
  {
    icon: 'ChefHat',
    title: 'Families on Holiday',
    color: 'bg-orange-50 border-orange-100',
    iconColor: 'text-orange-600',
    description:
      'Make your cottage, homestay or resort stay more convenient by finding everyday shopping options in one app.',
    benefits: ['Useful for a family stay', 'Find listed nearby products', 'Convenient mobile browsing'],
  },
  {
    icon: 'Building2',
    title: 'Cottage & Resort Guests',
    color: 'bg-purple-50 border-purple-100',
    iconColor: 'text-purple-600',
    description:
      'Whether you are at a resort, cottage or holiday property, browse available products without first searching unfamiliar shops.',
    benefits: ['For different kinds of stays', 'Browse before you shop', 'Discover participating businesses'],
  },
  {
    icon: 'Store',
    title: 'Participating Businesses',
    color: 'bg-green-50 border-green-100',
    iconColor: 'text-green-600',
    description:
      'Local shops and food businesses can list available products for tourists using MistyGo.',
    benefits: ['Reach visiting customers', 'Show available products', 'Support local discovery'],
  },
];
