import type { Metadata } from "next";

export const metadata: Metadata = { title: "Privacy Policy — Rule The World" };

export default function PrivacyPage() {
  return (
    <main style={{ maxWidth: 720, margin: "0 auto", padding: "32px 20px", fontFamily: "system-ui, sans-serif", lineHeight: 1.6 }}>
      <h1>Privacy Policy</h1>
      <p><em>Last updated: 1 December 2026</em></p>

      <h2>What we collect</h2>
      <ul>
        <li><strong>Precise location.</strong> Rule The World records your location, including in the
        background, to determine which map tiles you visit and capture. Location data is linked to
        your account.</li>
        <li><strong>Account information.</strong> Your email address, display name, and password
        (hashed) when you sign up with email. If you sign in with Apple or Google, we receive your
        name, email address, and a provider-issued identifier.</li>
        <li><strong>Gameplay data.</strong> Tiles visited and owned, coins, power-ups, quest
        progress, rankings, and banner customisation.</li>
      </ul>

      <h2>How we use it</h2>
      <ul>
        <li>To operate the game: recording visited tiles, computing territory, rankings, quests, and rewards.</li>
        <li>To authenticate you and keep your progress synchronised across devices.</li>
      </ul>
      <p>We do not use your data for advertising, and we do not sell or share your personal
      information with third parties for their own marketing. We do not track you across other
      apps or websites.</p>

      <h2>Where it is stored</h2>
      <p>Data is processed on servers hosted by Vercel and stored in a Postgres database (Neon).
      Sign-in providers (Apple, Google) process authentication data under their own privacy
      policies.</p>

      <h2>Background location</h2>
      <p>If you grant &quot;Always&quot; location access, the app continues to record tile visits while
      closed so your territory stays up to date. You can revoke or downgrade this permission at
      any time in iOS Settings; the app continues to work with &quot;While Using&quot; access.</p>

      <h2>Data retention and deletion</h2>
      <p>Your data is kept while your account is active. You can permanently delete your account
      and all associated data from <strong>Profile → Delete account</strong> in the app. Logging out
      removes local account data from your device, including visits that have not yet synced.</p>

      <h2>Security</h2>
      <p>All traffic between the app and our servers uses HTTPS. Passwords are stored hashed.
      Sessions use bearer tokens that expire after 30 days.</p>

      <h2>Children</h2>
      <p>The app is not directed at children under 13, and we do not knowingly collect data from them.</p>

      <h2>Changes</h2>
      <p>We may update this policy; the &quot;Last updated&quot; date above reflects the current version.</p>

      <h2>Contact</h2>
      <p>Questions about this policy: <a href="mailto:support@skorulis.com">support@skorulis.com</a></p>
    </main>
  );
}
