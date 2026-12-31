import { lang } from "./strings"

// The privacy policy (account-ui.md /privacy). Facts, in the order a reader asks them; every claim matches hosting.md.
// Who runs Sippet: GDPR Art. 13 needs the controller's name and contact.
export const operator = { name: "Tim Zolleis", email: "tim@zolleis.net" }

export const updated = "2026-12-31"

export interface PrivacyPolicy {
  readonly title: string
  readonly intro: string
  readonly updatedOn: string
  readonly sections: ReadonlyArray<{ readonly title: string; readonly paragraphs: ReadonlyArray<string> }>
}

const de: PrivacyPolicy = {
  title: "Datenschutz",
  intro: "Sippet bewahrt deine Rezepte. Es speichert nur, was es dafür braucht, zeigt keine Werbung und verfolgt dich nicht.",
  updatedOn: "Stand",
  sections: [
    {
      title: "Wer verantwortlich ist",
      paragraphs: [`${operator.name}, ${operator.email}. Schreib an diese Adresse für alles, was deine Daten betrifft.`],
    },
    {
      title: "Was Sippet speichert",
      paragraphs: [
        "Dein Konto: Name und E-Mail-Adresse aus deiner Einladung, die öffentlichen Schlüssel deiner Passkeys (Face ID, Touch ID und dein Gerätecode bleiben auf deinem Gerät), deine Anmeldungen mit IP-Adresse und Browser zum Schutz deines Kontos, und welche Programme du verbunden hast (Claude, die Sippet-App).",
        "Deine Bibliothek: Rezepte mit allen Überarbeitungen und ihrer Quelle, Tags, Sammlungen, der Papierkorb und wer was geändert hat (Claude oder ein Gerät, mit seinem Namen und einer zufälligen Kennung).",
        "Rechtsgrundlage ist Art. 6 Abs. 1 lit. b DSGVO: Ohne diese Daten kann Sippet deine Rezepte nicht bewahren.",
      ],
    },
    {
      title: "Wo die Daten liegen",
      paragraphs: [
        "Sippet läuft bei Cloudflare (Workers, D1, Durable Objects), die deine Daten in unserem Auftrag verarbeiten. Dabei können Daten außerhalb der EU verarbeitet werden; Cloudflare ist nach dem EU-U.S. Data Privacy Framework zertifiziert und hat Standardvertragsklauseln unterzeichnet. Cloudflare verarbeitet IP-Adressen, um Anfragen auszuliefern und den Dienst zu schützen. Sippet selbst führt keine Zugriffsprotokolle.",
      ],
    },
    {
      title: "Claude",
      paragraphs: [
        "Wenn du Claude verbindest, liest und schreibt Claude in deiner Bibliothek. Was Claude dabei sieht, verarbeitet Anthropic nach deiner eigenen Vereinbarung mit Anthropic. Sippet schickt von sich aus nichts an Anthropic. Du kannst Claude jederzeit auf der Kontoseite trennen.",
      ],
    },
    {
      title: "Die App",
      paragraphs: [
        "Die App hält eine Kopie deiner Bibliothek und deine Einstellungen auf deinem Gerät, damit sie offline funktioniert. Timer laufen über das System deines Geräts. Die App enthält keine Analyse, keine Werbung und keine Programme anderer Anbieter.",
      ],
    },
    {
      title: "Cookies",
      paragraphs: ["Ein einziges Cookie hält dich auf dieser Seite angemeldet. Es gibt keine Cookies zur Analyse oder Werbung."],
    },
    {
      title: "Wie lange",
      paragraphs: [
        "Solange du dein Konto hast. Rezepte im Papierkorb werden nach 30 Tagen gelöscht.",
        "Du kannst dein Konto jederzeit löschen, auf der Kontoseite oder in den Einstellungen der App. Dann ist sofort alles weg: Rezepte, Tags, Sammlungen, Passkeys, Verbindungen, Name und E-Mail-Adresse. Deine Geräte löschen ihre Kopie, sobald sie sich wieder melden oder du dich abmeldest. Cloudflares Wiederherstellung zu einem früheren Zeitpunkt kann gelöschte Daten noch bis zu 30 Tage enthalten; Sippet stellt gelöschte Konten nie wieder her.",
      ],
    },
    {
      title: "Deine Rechte",
      paragraphs: [
        `Du hast das Recht auf Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung, Datenübertragbarkeit und Widerspruch. Schreib dafür an ${operator.email}. Du kannst dich außerdem bei einer Datenschutz-Aufsichtsbehörde beschweren.`,
      ],
    },
  ],
}

const en: PrivacyPolicy = {
  title: "Privacy",
  intro: "Sippet keeps your recipes. It stores only what it needs for that, shows no ads, and doesn't track you.",
  updatedOn: "Last updated",
  sections: [
    {
      title: "Who is responsible",
      paragraphs: [`${operator.name}, ${operator.email}. Write to this address about anything concerning your data.`],
    },
    {
      title: "What Sippet stores",
      paragraphs: [
        "Your account: the name and e-mail address from your invitation, your passkeys' public keys (Face ID, Touch ID and your device code stay on your device), your sign-ins with IP address and browser to protect your account, and which programs you connected (Claude, the Sippet app).",
        "Your library: recipes with every revision and their source, tags, collections, the trash, and who changed what (Claude or a device, with its name and a random identifier).",
        "The legal basis is Art. 6(1)(b) GDPR: without this data, Sippet can't keep your recipes.",
      ],
    },
    {
      title: "Where the data lives",
      paragraphs: [
        "Sippet runs on Cloudflare (Workers, D1, Durable Objects), which processes your data on our behalf. Data may be processed outside the EU; Cloudflare is certified under the EU-U.S. Data Privacy Framework and has signed Standard Contractual Clauses. Cloudflare processes IP addresses to deliver requests and protect the service. Sippet itself keeps no access logs.",
      ],
    },
    {
      title: "Claude",
      paragraphs: [
        "When you connect Claude, Claude reads and writes in your library. What Claude sees is processed by Anthropic under your own agreement with Anthropic. Sippet sends nothing to Anthropic on its own. You can disconnect Claude on the account page at any time.",
      ],
    },
    {
      title: "The app",
      paragraphs: [
        "The app keeps a copy of your library and your settings on your device, so it works offline. Timers run through your device's system. The app contains no analytics, no ads, and no third-party code.",
      ],
    },
    {
      title: "Cookies",
      paragraphs: ["A single cookie keeps you signed in on this site. There are no analytics or advertising cookies."],
    },
    {
      title: "How long",
      paragraphs: [
        "As long as you have your account. Recipes in the trash are deleted after 30 days.",
        "You can delete your account at any time, on the account page or in the app's settings. Then everything is gone at once: recipes, tags, collections, passkeys, connections, name and e-mail address. Your devices delete their copy as soon as they connect again or you sign out. Cloudflare's point-in-time recovery may still hold deleted data for up to 30 days; Sippet never restores deleted accounts.",
      ],
    },
    {
      title: "Your rights",
      paragraphs: [
        `You have the right to access, rectification, erasure, restriction of processing, data portability, and to object. Write to ${operator.email}. You can also complain to a data protection supervisory authority.`,
      ],
    },
  ],
}

export const privacy = lang === "de" ? de : en
