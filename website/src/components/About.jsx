import { ShoppingBasket, Store, MapPin, Clock3 } from 'lucide-react';

const benefits = [
  { icon: ShoppingBasket, title: 'Everyday essentials', description: 'Find groceries and daily necessities for your stay.' },
  { icon: Store, title: 'Nearby businesses', description: 'Discover products from participating shops around Vattavada.' },
  { icon: MapPin, title: 'Made for your trip', description: 'Browse available products without searching unfamiliar streets.' },
  { icon: Clock3, title: 'More time to explore', description: 'Spend less time looking for shops and more time enjoying Vattavada.' },
];

export default function About() {
  return (
    <section id="about" className="py-24 bg-white">
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
        <div className="max-w-3xl mx-auto text-center mb-14">
          <div className="inline-block px-4 py-1.5 bg-red-50 rounded-full mb-4">
            <span className="text-xs font-semibold text-[#C41E34] uppercase tracking-wider">Your Vattavada trip</span>
          </div>
          <h2 className="text-3xl sm:text-4xl font-extrabold text-gray-900 leading-tight mb-6">
            Visiting Vattavada? We&apos;ve Got You Covered.
          </h2>
          <p className="text-gray-500 leading-relaxed mb-4 text-base">
            Visiting the beautiful hills of Vattavada, Idukki?
          </p>
          <p className="text-gray-500 leading-relaxed mb-4 text-base">
            Whether you&apos;re staying at a homestay, cottage, resort or holiday property, getting everyday essentials in an unfamiliar destination can sometimes be inconvenient.
          </p>
          <p className="text-gray-500 leading-relaxed mb-4 text-base">That&apos;s where MistyGo comes in.</p>
          <p className="text-gray-500 leading-relaxed mb-4 text-base">
            MistyGo helps tourists discover and order available products from participating shops in and around Vattavada through a simple mobile application.
          </p>
          <p className="text-gray-500 leading-relaxed text-base">
            From groceries and daily essentials to food and other available products, we aim to make your stay more comfortable and convenient.
          </p>
        </div>

        <div className="grid sm:grid-cols-2 lg:grid-cols-5 gap-4">
          {benefits.map(({ icon: Icon, title, description }) => (
            <div key={title} className="feature-card p-5 bg-white rounded-2xl border border-gray-100 shadow-sm">
              <div className="w-11 h-11 bg-red-50 rounded-xl flex items-center justify-center mb-4">
                <Icon size={21} className="text-[#C41E34]" />
              </div>
              <h3 className="font-bold text-gray-900 mb-2 text-sm">{title}</h3>
              <p className="text-gray-500 text-sm leading-relaxed">{description}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
