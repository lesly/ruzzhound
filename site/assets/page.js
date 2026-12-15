// Sections rise in once, and the large line lights up word by word. Without JavaScript everything is simply visible.
const root = document.documentElement;
root.classList.add("js");

const sections = new IntersectionObserver((entries) => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    entry.target.classList.add("in");
    sections.unobserve(entry.target);
  }
}, { rootMargin: "0px 0px -10% 0px" });
document.querySelectorAll(".reveal").forEach((section) => sections.observe(section));

const line = document.querySelector(".tagline p");
if (line) {
  const words = [];
  for (const node of [...line.childNodes]) {
    if (node.nodeType !== Node.TEXT_NODE) continue;
    const parts = node.textContent.trim().split(/\s+/).map((word) => {
      const span = document.createElement("span");
      span.textContent = word;
      words.push(span);
      return span;
    });
    node.replaceWith(...parts.flatMap((span) => [span, " "]));
  }
  let waiting = false;
  const light = () => {
    waiting = false;
    const box = line.getBoundingClientRect();
    const start = innerHeight * 0.85;
    const progress = (start - box.top) / (innerHeight * 0.45);
    words.forEach((word, index) => word.classList.toggle("on", progress > index / words.length));
  };
  const request = () => {
    if (waiting) return;
    waiting = true;
    requestAnimationFrame(light);
  };
  addEventListener("scroll", request, { passive: true });
  addEventListener("resize", request);
  light();
}

// Counts a click on Download, without waiting for the answer: the download must work when the counter does not.
for (const link of document.querySelectorAll('a[href$=".dmg"]')) {
  const place = link.closest(".nav") ? "top bar" : link.closest(".hero") ? "first screen" : "bottom";
  link.addEventListener("click", () => window.umami?.track("download_started", { place }));
}
