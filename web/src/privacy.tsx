import { Frame, mount, PageHeader } from "./app/frame"
import { privacy, updated } from "./app/privacy-text"
import { formatDate } from "./app/strings"

// The privacy policy (account-ui.md /privacy): static text, linked from every page and from the app.
function Privacy() {
  return (
    <Frame width="wide">
      <PageHeader title={privacy.title} description={privacy.intro} />
      <article className="flex flex-col gap-group">
        {privacy.sections.map((section) => (
          <section key={section.title} className="flex flex-col gap-related">
            <h2 className="text-heading">{section.title}</h2>
            {section.paragraphs.map((paragraph) => (
              <p key={paragraph} className="text-body text-pretty text-muted-foreground">
                {paragraph}
              </p>
            ))}
          </section>
        ))}
        <p className="text-caption text-muted-foreground">
          {privacy.updatedOn}: {formatDate(updated)}
        </p>
      </article>
    </Frame>
  )
}

mount(<Privacy />)
