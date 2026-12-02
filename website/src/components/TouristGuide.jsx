import { Compass, House, ShoppingBasket, Store, Clock3 } from 'lucide-react';

const benefits = [
  { icon: ShoppingBasket, text: 'Convenient shopping during your trip.' },
  { icon: Store, text: 'Discover products from participating nearby businesses.' },
  { icon: ShoppingBasket, text: 'Order groceries and everyday essentials.' },
  { icon: Compass, text: 'Spend less time searching for shops.' },
  { icon: Clock3, text: 'Enjoy more time exploring Vattavada.' },
];

export default function TouristGuide() {
  return (
    <section id="visiting-vattavada" className="py-24" style={{ background: 'linear-gradient(135deg, #fff5f6 0%, #ffffff 60%, #fff0f2 100%)' }}>
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 grid lg:grid-cols-2 gap-12 items-center">
        <div className="relative min-h-72 sm:min-h-96 rounded-3xl overflow-hidden bg-gradient-to-br from-emerald-100 via-green-200 to-sky-200 p-8 flex items-end">
          <div aria-hidden="true" className="absolute inset-0 opacity-70">
            <div className="absolute bottom-0 -left-10 w-[75%] h-[70%] rounded-[50%] bg-emerald-700/70" />
            <div className="absolute bottom-0 -right-12 w-[78%] h-[83%] rounded-[50%] bg-emerald-800/60" />
            <div className="absolute top-10 right-10 w-20 h-20 rounded-full bg-amber-200/80" />
            <div className="absolute bottom-10 left-1/3 w-28 h-24 bg-amber-50 rounded-t-2xl shadow-lg" />
            <div className="absolute bottom-10 left-[calc(33.333%+2.25rem)] w-12 h-14 bg-amber-800 rounded-t-full" />
          </div>
          <div className="relative z-10 rounded-2xl bg-white/90 backdrop-blur px-5 py-4 shadow-lg">
            <div className="flex items-center gap-2 text-[#C41E34] mb-1"><House size={18} /><span className="text-xs font-semibold uppercase tracking-wide">For your hill stay</span></div>
            <p className="text-sm font-bold text-gray-900">A little more convenience, wherever you stay.</p>
          </div>
        </div>

        <div>
          <div className="inline-block px-4 py-1.5 bg-red-50 rounded-full mb-4">
            <span className="text-xs font-semibold text-[#C41E34] uppercase tracking-wider">For visitors &amp; families</span>
          </div>
          <h2 className="text-3xl sm:text-4xl font-extrabold text-gray-900 leading-tight mb-5">Visiting Vattavada? We&apos;ve Got You Covered.</h2>
          <p className="text-gray-500 leading-relaxed mb-4">Visiting the beautiful hills of Vattavada, Idukki?</p>
          <p className="text-gray-500 leading-relaxed mb-4">Whether you&apos;re staying at a homestay, cottage, resort or holiday property, getting everyday essentials in an unfamiliar destination can sometimes be inconvenient.</p>
          <p className="text-gray-700 font-semibold leading-relaxed mb-2">That&apos;s where MistyGo comes in.</p>
          <p className="text-gray-500 leading-relaxed mb-4">MistyGo helps tourists discover and order available products from participating shops in and around Vattavada through a simple mobile application.</p>
          <p className="text-gray-500 leading-relaxed mb-7">From groceries and daily essentials to food and other available products, we aim to make your stay more comfortable and convenient.</p>
          <ul className="grid sm:grid-cols-2 gap-3">
            {benefits.map(({ icon: Icon, text }) => (
              <li key={text} className="flex items-start gap-3 text-sm text-gray-700">
                <span className="w-8 h-8 rounded-lg bg-red-50 flex items-center justify-center flex-shrink-0"><Icon size={16} className="text-[#C41E34]" /></span>
                <span className="pt-1">{text}</span>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </section>
  );
}
