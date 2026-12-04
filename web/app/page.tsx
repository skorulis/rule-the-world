import type { Metadata } from "next";
import Image from "next/image";
import Link from "next/link";
import localFont from "next/font/local";
import styles from "./page.module.css";

const displayFont = localFont({
  src: "./fonts/CinzelDecorative-Black.ttf",
  variable: "--font-display",
  weight: "900",
  style: "normal",
  display: "swap",
});

const testFlightURL: string | null = "https://testflight.apple.com/join/azMByN8G";

const description =
  "Turn your real-world walks into a territory-building adventure. Explore, capture tiles, and outplay your rivals in Rule The World for iPhone.";

export const metadata: Metadata = {
  title: "Rule The World — Your world. Your territory.",
  description,
  openGraph: {
    title: "Rule The World — Your world. Your territory.",
    description,
    type: "website",
  },
  twitter: {
    card: "summary",
    title: "Rule The World — Your world. Your territory.",
    description,
  },
};

const steps = [
  {
    number: "01",
    label: "GET OUT THERE",
    title: "Take the scenic route.",
    description:
      "Your real-world walks chart the map. Discover tiles in the neighbourhoods you visit and turn everyday exploring into an adventure.",
    image: "/images/landing/explore.jpeg",
    width: 704,
    height: 1524,
    alt: "An explorer following a winding trail through green, tile-covered hills",
  },
  {
    number: "02",
    label: "MAKE YOUR MARK",
    title: "Claim a little more world.",
    description:
      "Visit places to capture tiles and expand your territory. Compete for land and climb the ranks from Wanderer to King.",
    image: "/images/landing/capture.jpg",
    width: 473,
    height: 1024,
    alt: "An explorer planting a flag on a glowing green tile beneath a city skyline",
  },
  {
    number: "03",
    label: "PLAY YOUR NEXT MOVE",
    title: "A walk. With strategy.",
    description:
      "Earn and deploy maneuvers to move your troops. Explore further, fortify your territory, and outplay your rivals.",
    image: "/images/landing/maneuver.jpeg",
    width: 704,
    height: 1524,
    alt: "An explorer beneath three glowing maneuver emblems",
  },
];

function BetaAction({ className }: { className?: string }) {
  return testFlightURL ? (
    <a className={className} href={testFlightURL}>
      Join the TestFlight beta <span aria-hidden="true">↗</span>
    </a>
  ) : (
    <span className={className}>Coming soon to TestFlight</span>
  );
}

export default function Page() {
  return (
    <div className={`${styles.page} ${displayFont.variable}`}>
      <a className={styles.skipLink} href="#main">Skip to content</a>
      <header className={styles.header}>
        <a className={styles.brand} href="#" aria-label="Rule The World home">
          <Image src="/images/landing/app-icon.png" alt="" width={44} height={44} />
          <span>Rule The World</span>
        </a>
        <nav className={styles.nav} aria-label="Main navigation">
          <a href="#how-it-works">The adventure</a>
          <a className={styles.navBeta} href="#beta">Get the game <span aria-hidden="true">↗</span></a>
        </nav>
      </header>

      <main id="main">
        <section className={styles.hero} aria-labelledby="hero-title">
          <div className={styles.heroCopy}>
            <p className={styles.eyebrow}><span className={styles.dot} /> A REAL-WORLD ADVENTURE · FOR iPHONE</p>
            <h1 id="hero-title">Your world.<br />Your <em>territory.</em></h1>
            <p className={styles.intro}>
              There’s an adventure just outside your door. Turn your everyday
              walks into a quest to explore, capture territory, and rule the map.
            </p>
            <div className={styles.heroActions}>
              <BetaAction className={testFlightURL ? styles.primaryButton : styles.comingSoon} />
              <a className={styles.textLink} href="#how-it-works">See how it works <span aria-hidden="true">↓</span></a>
            </div>
            <p className={styles.platformNote}>Made for the real world. Played on iPhone.</p>
          </div>
          <div className={styles.heroArt}>
            <span className={styles.artLabel}>EVERY ADVENTURE STARTS WITH A STEP</span>
            <div className={styles.heroImageFrame}>
              <Image
                src="/images/landing/explore.jpeg"
                alt="A cheerful explorer discovering a trail of green tiles through a mountain landscape"
                width={704}
                height={1524}
                sizes="(max-width: 700px) 78vw, (max-width: 1100px) 36vw, 390px"
                preload
                className={styles.heroImage}
              />
            </div>
            <div className={styles.artBadge}><span aria-hidden="true">↗</span><div>Go a little further.<small>Make it your territory.</small></div></div>
          </div>
        </section>

        <div className={styles.ribbon} aria-hidden="true">
          <span>EXPLORE THE WORLD</span><span>✦</span><span>CAPTURE TERRITORY</span><span>✦</span><span>OUTPLAY YOUR RIVALS</span>
        </div>

        <section className={styles.howItWorks} id="how-it-works" aria-labelledby="how-title">
          <div className={styles.sectionHeading}>
            <div><p className={styles.eyebrow}>YOUR NEXT ADVENTURE</p><h2 id="how-title">The world is your<br /><em>playing field.</em></h2></div>
            <p>No imaginary world to escape to. Just a new way to discover the one around you.</p>
          </div>
          <div className={styles.steps}>
            {steps.map((step) => (
              <article className={styles.step} key={step.number}>
                <div className={styles.stepArt}>
                  <Image src={step.image} alt={step.alt} width={step.width} height={step.height} sizes="(max-width: 700px) 84vw, 30vw" />
                  <span className={styles.stepNumber}>{step.number}</span>
                </div>
                <div className={styles.stepCopy}>
                  <p className={styles.eyebrow}>{step.label}</p>
                  <h3>{step.title}</h3>
                  <p>{step.description}</p>
                </div>
              </article>
            ))}
          </div>
        </section>

        <section className={styles.beta} id="beta" aria-labelledby="beta-title">
          <div className={styles.betaIcon}><Image src="/images/landing/app-icon.png" alt="" width={88} height={88} /></div>
          <p className={styles.eyebrow}>YOUR NEIGHBOURHOOD IS JUST THE BEGINNING</p>
          <h2 id="beta-title">A whole world.<br /><em>Yours to explore.</em></h2>
          <p className={styles.betaDescription}>
            {testFlightURL
              ? "Rule The World is available in beta for iPhone. Join on TestFlight and start your adventure."
              : "The public TestFlight beta is on its way. Check back here for your invitation to start exploring."}
          </p>
          <BetaAction className={testFlightURL ? styles.goldButton : styles.betaStatus} />
          <p className={styles.betaNote}>For iPhone · Native iOS game · Not playable in your browser</p>
        </section>
      </main>

      <footer className={styles.footer}>
        <div><span className={styles.footerBrand}>Rule The World</span><p>Outside is where it begins.</p></div>
        <nav aria-label="Footer navigation"><Link href="/privacy">Privacy policy</Link><a href="mailto:support@skorulis.com">Contact</a></nav>
      </footer>
    </div>
  );
}
