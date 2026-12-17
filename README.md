# MistyGo – Hotel Supply & Food Marketplace

MistyGo is a multi-platform marketplace designed to connect hotels, restaurants, suppliers and delivery personnel through a unified ordering platform.

The project combines a Django REST API, a Flutter mobile application and a React website to support hotel supply management, restaurant food ordering, inventory tracking and order delivery.

## 🚀 Project Overview

MistyGo consists of three main components:

| Component | Technology | Description |
|---|---|---|
| Backend | Django, Django REST Framework | REST API, authentication, business logic and database management |
| Mobile App | Flutter, Dart | Mobile application for platform users |
| Website | React, Vite, Tailwind CSS | Web-based frontend |

## ✨ Key Features

### 👤 User Management & Authentication
- Custom user authentication system.
- Role-based access control.
- Superadmin, Admin, Delivery and Hotel user roles.
- JWT authentication with access and refresh tokens.
- Hotel-based user association.

### 🏨 Hotel Supply Management
- Product catalogue management.
- Product categories.
- SKU-based product identification.
- Product pricing and stock management.
- Minimum order quantity configuration.
- Inventory history tracking.
- Stock adjustment records.

### 🍽️ Food Marketplace
- Food category management.
- Restaurant food listings.
- Vegetarian, non-vegetarian and vegan food types.
- Food pricing and availability management.
- Preparation time and serving information.
- Spice level, ingredients and allergen information.
- Restaurant partner registration and approval workflow.

### 🛒 Cart & Checkout
- Add and remove products from cart.
- Support for both hotel supply products and food items.
- Quantity management.
- Checkout management.
- Subtotal, tax and delivery charge calculation.

### 📦 Order Management
- Product and food order management.
- Order status tracking.
- Order history.
- Delivery assignment.
- Delivery status management.
- Payment status tracking.
- Refund-related order management.

### 💳 Payment Integration
- Razorpay payment gateway integration.
- Backend payment configuration.
- Flutter Razorpay integration.
- Webhook secret configuration.

### 📱 Mobile Application
- Flutter-based mobile application.
- REST API communication.
- Secure token storage.
- Image picker integration.
- Shared preferences.
- Firebase Core and Firebase Messaging dependencies.

## 🛠️ Technology Stack

### Backend
- Python
- Django 6.1
- Django REST Framework
- Django REST Framework Simple JWT
- MySQL
- Pillow
- Razorpay SDK
- Python Dotenv

### Frontend
- React 19
- JavaScript
- Vite
- Tailwind CSS 4
- Lucide React

### Mobile Application
- Flutter
- Dart
- HTTP
- Flutter Secure Storage
- Shared Preferences
- Image Picker
- Firebase Core
- Firebase Messaging
- Razorpay Flutter SDK

### Database
- MySQL

## 📂 Project Structure

```text
Product_Mart/
│
├── backend/
│   ├── accounts/
│   ├── cart/
│   ├── core/
│   ├── food/
│   ├── hotels/
│   ├── orders/
│   ├── products/
│   ├── config/
│   ├── requirements.txt
│   └── manage.py
│
├── flutter_app/
│   ├── lib/
│   ├── assets/
│   └── pubspec.yaml
│
└── website/
    ├── src/
    ├── public/
    ├── package.json
    └── vite.config.js
```

## ⚙️ Backend Installation

### 1. Clone the Repository

```bash
git clone https://github.com/dataforgeailabs-ai/Product_Mart.git

cd Product_Mart/backend
```

### 2. Create a Virtual Environment

**Windows**

```bash
python -m venv venv
venv\Scripts\activate
```

**Linux / macOS**

```bash
python3 -m venv venv
source venv/bin/activate
```

### 3. Install Dependencies

```bash
pip install -r requirements.txt
```

### 4. Configure Environment Variables

Create a `.env` file inside the `backend` directory.

```env
DJANGO_SECRET_KEY=your-secret-key
DJANGO_DEBUG=True
DJANGO_ALLOWED_HOSTS=localhost,127.0.0.1

DB_NAME=your_database_name
DB_USER=your_database_user
DB_PASSWORD=your_database_password
DB_HOST=127.0.0.1
DB_PORT=3306

RAZORPAY_KEY_ID=
RAZORPAY_KEY_SECRET=
RAZORPAY_WEBHOOK_SECRET=
```

Create the corresponding MySQL database before proceeding.

### 5. Run Database Migrations

```bash
python manage.py migrate
```

### 6. Create a Superuser

```bash
python manage.py createsuperuser
```

### 7. Start the Development Server

```bash
python manage.py runserver
```

Backend API:

```text
http://127.0.0.1:8000/
```

## 🌐 Website Installation

Navigate to the website directory:

```bash
cd website
```

Install dependencies:

```bash
npm install
```

Start the development server:

```bash
npm run dev
```

Create a production build:

```bash
npm run build
```

Run lint checks:

```bash
npm run lint
```

## 📱 Flutter Application Setup

Navigate to the Flutter application:

```bash
cd flutter_app
```

Install dependencies:

```bash
flutter pub get
```

Run the application:

```bash
flutter run
```

Firebase and payment gateway configuration may be required for the corresponding features.

## 🔗 Backend API Structure

The backend exposes the following main API route groups:

| Endpoint | Purpose |
|---|---|
| `/api/token/` | JWT authentication |
| `/api/token/refresh/` | Refresh authentication token |
| `/api/accounts/` | User and account management |
| `/api/` | Core application APIs |
| `/api/products/` | Product management |
| `/api/hotels/` | Hotel management |
| `/api/orders/` | Order management |
| `/api/cart/` | Cart operations |
| `/api/food/` | Food marketplace |

Refer to the individual Django applications for endpoint details.

## 🌿 Git Branches

The repository uses separate branches for development and production-oriented work:

- `main` – Default repository branch.
- `dev` – Development branch.
- `live` – Production-oriented branch.

Check the relevant branch before making changes.

## 🔐 Security

- Environment variables are used for sensitive configuration.
- Database credentials should never be committed.
- Payment gateway secrets must remain private.
- Production deployments should use `DEBUG=False`.
- Configure allowed hosts and HTTPS appropriately.

## 🎯 Project Goals

MistyGo aims to bring hotel supply ordering and restaurant food ordering into one platform, simplifying product discovery, purchasing, inventory management and delivery operations.

## 👨‍💻 Project Repository

**Repository:** [dataforgeailabs-ai/Product_Mart](https://github.com/dataforgeailabs-ai/Product_Mart)

**Website:** [Download App](https://mistygo.vercel.app/)

**Developer:** Avinash R

**Portfolio:** [avinashr-portfolio.vercel.app](https://avinashr-portfolio.vercel.app)
