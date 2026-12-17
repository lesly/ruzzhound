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

// The small scenes in the cards only run while they can be seen.
const cards = document.querySelector(".bento");
if (cards) new IntersectionObserver(([entry]) => cards.classList.toggle("live", entry.isIntersecting)).observe(cards);

// The buried cable runs from the hole the dog digs to the socket of the server, wherever the two are on this screen.
const cable = document.querySelector(".buried");
if (cable) {
  const layers = ["shade", "halo", "edge", "body", "core", "gleam", "pulse"].map((name) => {
    const path = document.createElementNS("http://www.w3.org/2000/svg", "path");
    path.setAttribute("class", name);
    return cable.appendChild(path);
  });
  const under = cable.parentElement;
  const draw = () => {
    const ground = under.getBoundingClientRect();
    const dog = document.querySelector(".digger").getBoundingClientRect();
    const server = under.querySelector(".server").getBoundingClientRect();
    const x = dog.left - ground.left + dog.width * 0.76;
    const endX = server.left - ground.left + server.width * 0.16;
    const endY = server.top - ground.top + server.height * 0.765;
    const down = endX - 58;
    const path = [
      `M${x} -30`,
      `C${x} 70 ${x + 60} 84 ${x + (down - x) * 0.45} 92`,
      `S${down} 130 ${down + 6} 290`,
      `C${down + 10} ${endY - 120} ${down - 14} ${endY - 60} ${down - 4} ${endY - 14}`,
      `S${endX - 30} ${endY + 14} ${endX} ${endY}`,
    ].join("");
    for (const layer of layers) layer.setAttribute("d", path);
  };
  new ResizeObserver(draw).observe(under);
  draw();
}

// Counts a click on Download, without waiting for the answer: the download must work when the counter does not.
for (const link of document.querySelectorAll('a[href$=".dmg"]')) {
  const place = link.closest(".nav") ? "top bar" : link.closest(".hero") ? "first screen"
    : link.closest(".post-end") ? "end of post" : "bottom";
  link.addEventListener("click", () => window.umami?.track("download_started", { place }));
}
