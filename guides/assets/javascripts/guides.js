(function () {
  "use strict"

  var root = document.documentElement

  // Arriving: a guide's sections come in from the right and the index's guides from
  // the left, so moving between the two levels reads as a pan.
  document.querySelectorAll("[data-arrive]").forEach(function (pane) {
    pane.classList.add(pane.dataset.arrive)
  })

  // The version menu opens the chosen version of the guides at its index.
  document.querySelectorAll("[data-version-menu]").forEach(function (menu) {
    menu.addEventListener("change", function () { window.location.href = menu.value })
  })

  // The hamburger: on a narrow screen the contents are a drawer from the left.
  var hamburger = document.querySelector(".hamburger")
  var contents = document.getElementById("contents")
  var backdrop = document.querySelector(".backdrop")
  function setDrawer(open) {
    contents.classList.toggle("open", open)
    if (open) contents.classList.add("fadeInLeft")
    backdrop.hidden = !open
    hamburger.setAttribute("aria-expanded", String(open))
    document.body.classList.toggle("drawer-open", open)
  }
  if (hamburger && contents && backdrop) {
    hamburger.addEventListener("click", function () { setDrawer(!contents.classList.contains("open")) })
    backdrop.addEventListener("click", function () { setDrawer(false) })
    contents.addEventListener("click", function (event) { if (event.target.closest("a")) setDrawer(false) })
    document.addEventListener("keydown", function (event) {
      if (event.key === "Escape" && contents.classList.contains("open")) { setDrawer(false); hamburger.focus() }
    })
  }

  // The Copy button.
  document.addEventListener("click", function (event) {
    var button = event.target.closest(".copy")
    if (!button || !navigator.clipboard) return
    navigator.clipboard.writeText(button.dataset.copy).then(function () {
      button.textContent = "Copied"
      setTimeout(function () { button.textContent = "Copy" }, 2000)
    })
  })

  // The theme toggle: a choice is kept in localStorage["theme"] for the head script to read.
  // Unlike a Fusion application's, the absence of one means dark, so System is stored.
  var themeChoices = Array.prototype.slice.call(document.querySelectorAll("[data-theme-choice]"))
  function storedTheme() {
    try { return localStorage.getItem("theme") } catch (error) { return null }
  }
  function markTheme() {
    var chosen = storedTheme() || "dark"
    themeChoices.forEach(function (button) {
      button.classList.toggle("chosen", button.dataset.themeChoice === chosen)
    })
  }
  themeChoices.forEach(function (button) {
    button.addEventListener("click", function () {
      var choice = button.dataset.themeChoice
      try { localStorage.setItem("theme", choice) } catch (error) {}
      root.dataset.theme = choice !== "system" ? choice : (window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light")
      markTheme()
    })
  })
  markTheme()

  // The current section: the last heading above the line a reader reads at.
  var links = Array.prototype.slice.call(document.querySelectorAll(".chapters a"))
  var headings = links.map(function (link) {
    return document.getElementById(decodeURIComponent(link.hash.slice(1)))
  })
  function markChapter() {
    var current = -1
    headings.forEach(function (heading, index) {
      if (heading && heading.getBoundingClientRect().top < 120) current = index
    })
    links.forEach(function (link, index) {
      var isCurrent = index === current
      if (isCurrent && !link.classList.contains("current") && link.scrollIntoView) {
        link.scrollIntoView({ block: "nearest" })
      }
      link.classList.toggle("current", isCurrent)
    })
  }
  if (links.length) {
    window.addEventListener("scroll", markChapter, { passive: true })
    markChapter()
  }

// An animated picture plays once when the page loads, and again when the pointer rests on it.
document.querySelectorAll(".prose img[src$='.gif']").forEach(function (picture) {
  picture.addEventListener("mouseenter", function () {
    var source = picture.src
    picture.src = ""
    picture.src = source
  })
})

  // A picture opens at full size when clicked, over the page; a click or Escape closes it.
  var viewer = document.createElement("div")
  viewer.className = "picture-viewer"
  viewer.hidden = true
  viewer.innerHTML = '<img alt="">'
  document.body.appendChild(viewer)
  function closeViewer() { viewer.hidden = true; document.body.classList.remove("viewing") }
  viewer.addEventListener("click", closeViewer)
  document.addEventListener("keydown", function (event) { if (event.key === "Escape" && !viewer.hidden) closeViewer() })
  document.querySelectorAll(".prose img").forEach(function (picture) {
    picture.addEventListener("click", function () {
      var full = viewer.querySelector("img")
      full.src = picture.src
      full.alt = picture.alt
      viewer.hidden = false
      document.body.classList.add("viewing")
    })
  })

  // Back to top.
  var top = document.querySelector(".back-to-top")
  if (top) {
    window.addEventListener("scroll", function () { top.hidden = window.scrollY < 600 }, { passive: true })
  }
})()
