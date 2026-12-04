import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Rule The World",
  description:
    "Explore the real world, capture tiles, and build your territory in Rule The World, a real-world adventure game for iPhone.",
};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
