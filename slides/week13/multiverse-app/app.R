# ---------------------------------------------------------------------------
# The garden of forking weights: pick the weighting choices for the Upshot/
# Siena Florida poll (September 2016) and see the estimate they produce.
#
# Every combination of choices (960 of them) is precomputed by
# prepare_data.R, which reproduces the multiverse on the week 13 slides; the
# app only looks answers up. It opens on Siena's own choices. Each button
# shows the estimate you would get by switching to it, so the fastest way to
# manufacture a lead is right there on the screen. The histogram fills in
# only with the specifications the student has tried, so the full spread on
# the next slide isn't spoiled.
#
# Deliberately base R + shiny only. Every extra package is another wasm
# download when this runs in the browser through shinylive.
# ---------------------------------------------------------------------------

library(shiny)

mv <- read.csv("multiverse.csv", stringsAsFactors = FALSE)

TRUTH <- 47.82 - 49.02          # Florida 2016: Clinton 47.82, Trump 49.02
BLUE  <- "#0479a8"              # Clinton
RED   <- "#c5050c"              # Trump
GREY  <- "#b9b9b9"              # other / undecided
PURP  <- "#5a3d8a"              # the student's choices

# The choices, in display order. `options` maps the value stored in
# multiverse.csv to its button label; `siena` is what Siena did.
CHOICES <- list(
  demog = list(
    title = "Targets for gender, age and race",
    options = c("Voter file" = "Voter file", "CPS registered" = "Census: registered",
                "CPS citizens" = "Census: all citizens"),
    siena = "Voter file"),
  race = list(
    title = "Race",
    options = c("0" = "Don't weight", "1" = "Weight"),
    siena = "1"),
  educ = list(
    title = "Education (Census targets)",
    options = c(none = "Don't weight", college = "College degree", educ = "4 categories"),
    siena = "none"),
  race_x_college = list(          # only possible when weighting on both race and education
    title = "Race and education",
    options = c("0" = "Separately", "1" = "Interacted (race x college)"),
    siena = "0"),
  party_reg = list(
    title = "Party registration (voter file)",
    options = c("0" = "Don't weight", "1" = "Weight"),
    siena = "1"),
  region = list(
    title = "Region (voter file)",
    options = c("0" = "Don't weight", "1" = "Weight"),
    siena = "1"),
  turnout = list(
    title = "Turnout score (voter file)",
    options = c("0" = "Don't weight", "1" = "Weight"),
    siena = "1"),
  lv = list(
    title = "Who is a likely voter?",
    options = c(almost_certain = "Says \"almost certain\"", not_unlikely = "All but \"unlikely\"",
                likely_self = "Self-reported scale", turnout_score = "Turnout score",
                lv_prob = "Average of the two"),
    siena = "lv_prob")
)
GROUPS <- names(CHOICES)
SIENA  <- vapply(CHOICES, `[[`, "", "siena")

key_of <- function(s) paste(s[GROUPS], collapse = "|")
mv$key <- do.call(paste, c(lapply(GROUPS, function(g) as.character(mv[[g]])), sep = "|"))
stopifnot(!anyDuplicated(mv$key), nrow(mv) == 960)
row_of <- function(s) mv[match(key_of(s), mv$key), ]
# Race x college only exists when weighting on both race and education
can_interact <- function(s) s[["race"]] == "1" && s[["educ"]] != "none"
tidy <- function(s) { if (!can_interact(s)) s[["race_x_college"]] <- "0"; s }

lead_lab <- function(m, short = FALSE) {
  who <- if (m >= 0) (if (short) "C" else "Clinton") else (if (short) "T" else "Trump")
  sprintf(if (short) "%s+%.1f" else "%s +%.1f", who, abs(m))
}
lead_col <- function(m) if (m >= 0) BLUE else RED

# Histogram of the estimates the student has tried, as inline SVG, with the
# current estimate and the actual result marked.
hist_svg <- function(cur, tried) {
  W <- 400; H <- 205; L <- 8; R <- 8; TOP <- 26; BOT <- 30
  lo <- -9; hi <- 9; brk <- seq(lo, hi, by = 0.5)
  xs <- function(x) L + (x - lo) / (hi - lo) * (W - L - R)
  n  <- as.vector(table(cut(tried, brk, right = FALSE)))
  hy <- function(k) k / max(n, 5) * (H - TOP - BOT)
  here <- findInterval(cur, brk)
  bars <- vapply(seq_along(n), function(i) {
    if (n[i] == 0) return("")
    col <- if (i == here) PURP else if (brk[i] >= 0) "#a9cfe0" else "#eab0b2"
    sprintf('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s"/>',
            xs(brk[i]) + 0.6, H - BOT - hy(n[i]), xs(brk[i + 1]) - xs(brk[i]) - 1.2, hy(n[i]), col)
  }, "")
  ticks <- vapply(c(-6, -3, 0, 3, 6), function(t) {
    lab <- if (t == 0) "0" else lead_lab(t, short = TRUE)
    sprintf('<line x1="%.1f" x2="%.1f" y1="%d" y2="%d" stroke="#999"/><text x="%.1f" y="%d" text-anchor="middle" font-size="11" fill="#777">%s</text>',
            xs(t), xs(t), H - BOT, H - BOT + 4, xs(t), H - BOT + 16, sub("\\.0$", "", lab))
  }, "")
  # Labels for the two markers go on opposite sides so they never collide
  right_of_truth <- cur >= TRUTH
  mark <- function(x, col, lab, anchor_right, dash = "") {
    sprintf('<line x1="%.1f" x2="%.1f" y1="%d" y2="%d" stroke="%s" stroke-width="2" %s/><text x="%.1f" y="%d" text-anchor="%s" font-size="11.5" font-weight="700" fill="%s">%s</text>',
            xs(x), xs(x), TOP - 8, H - BOT, col, dash,
            xs(x) + if (anchor_right) 4 else -4, TOP - 12,
            if (anchor_right) "start" else "end", col, lab)
  }
  paste0(
    sprintf('<svg viewBox="0 0 %d %d" width="100%%" role="img" aria-label="Estimates from the specifications you have tried">', W, H),
    paste(bars, collapse = ""),
    sprintf('<line x1="%d" x2="%d" y1="%d" y2="%d" stroke="#999"/>', L, W - R, H - BOT, H - BOT),
    paste(ticks, collapse = ""),
    mark(TRUTH, "#333", "Actual result", anchor_right = !right_of_truth, dash = 'stroke-dasharray="4 3"'),
    mark(cur, PURP, "Your poll",            # ...but always point inward near the edges
         anchor_right = if (cur > hi - 2) FALSE else if (cur < lo + 2) TRUE else right_of_truth),
    sprintf('<text x="%.1f" y="%d" text-anchor="middle" font-size="11" fill="#777">Clinton - Trump margin in the specifications tried so far</text>',
            W / 2, H - 2),
    "</svg>")
}

css <- "
@import url('https://fonts.googleapis.com/css2?family=Red+Hat+Display:wght@400;700&family=Red+Hat+Text:wght@400;500;700&display=swap');
html, body { height:100%; }
body { font-family:'Red Hat Text',system-ui,sans-serif; background:#F7F7F7; color:#333;
       margin:0; padding:10px; font-size:14px; box-sizing:border-box; overflow:hidden; }
h1,h2,h3,h4 { font-family:'Red Hat Display',system-ui,sans-serif; margin:0 0 6px 0; }
/* fluidPage() wraps the UI in an auto-height .container-fluid; give it a
   definite height so the cards size to the frame and scroll inside it. */
body > .container-fluid { height:100%; padding:0; }
.wrap { display:flex; gap:14px; align-items:stretch; height:100%; }
.left { flex:0 0 420px; height:100%; }
.right { flex:1 1 auto; min-width:0; height:100%; }
.card { background:#fff; border:1px solid #e2e2e2; border-radius:8px; padding:12px;
        box-sizing:border-box; height:100%; overflow-y:auto; }
.headline { font-family:'Red Hat Display',sans-serif; font-weight:700; font-size:38px;
            line-height:1.05; margin:2px 0 6px 0; }
.stack { display:flex; height:16px; border-radius:3px; overflow:hidden; background:#fff; }
.stack div { height:16px; box-shadow:inset -2px 0 0 #fff; }
.stack div:last-child { box-shadow:none; }
.shares { display:flex; justify-content:space-between; font-size:12.5px; margin:3px 0 8px 0; }
.stats { font-size:12px; color:#666; line-height:1.5; padding-bottom:6px;
         border-bottom:1px solid #eee; }
.stats b { color:#333; }
.rec { margin-top:8px; padding-top:8px; border-top:1px solid #eee; font-size:12.5px; line-height:1.6; }
.rec b { font-family:'Red Hat Display',sans-serif; }
.hdr { display:flex; justify-content:space-between; align-items:center; gap:10px; }
.note { font-size:11.5px; color:#888; margin:2px 0 4px 0; line-height:1.35; }
.topic { font-weight:700; font-size:11.5px; text-transform:uppercase; letter-spacing:.05em;
         color:#777; margin:7px 0 3px 0; }
.btn-item { display:inline-block; margin:0 5px 3px 0; padding:3px 10px; border-radius:6px;
            border:1px solid #ccc; background:#fff; color:#444; cursor:pointer;
            font-family:'Red Hat Text',sans-serif; font-size:12.5px; line-height:1.25;
            text-align:left; white-space:nowrap; vertical-align:top; min-width:96px; }
.btn-item:hover { border-color:#999; }
.btn-item:disabled { opacity:.45; cursor:not-allowed; }
.btn-item:disabled .tag { color:#888; font-weight:500; }
.btn-on { background:#5a3d8a; border-color:#4c3376; color:#fff; font-weight:500; }
.tag { display:block; font-size:11px; font-weight:700; margin-top:1px; }
.btn-on .tag { color:#fff !important; opacity:.9; }
.siena { font-size:9.5px; font-weight:700; letter-spacing:.04em; text-transform:uppercase;
         color:#999; margin-left:5px; }
.btn-on .siena { color:#d9cdee; }
.btn-reset { border:1px solid #ccc; background:#fff; border-radius:6px; padding:4px 10px;
             font-size:12px; cursor:pointer; font-family:'Red Hat Text',sans-serif; }
.btn-reset:hover { border-color:#999; }
"

ui <- fluidPage(
  tags$head(tags$style(HTML(css))),
  div(class = "wrap",
    div(class = "left",
      div(class = "card",
        h4("Your estimate among likely voters"),
        uiOutput("result"),
        uiOutput("hist"),
        uiOutput("records")
      )
    ),
    div(class = "right",
      div(class = "card",
        div(class = "hdr",
            h4("Choose how to weight the poll"),
            actionButton("reset", "Back to Siena's choices", class = "btn-reset")),
        div(class = "note",
            "Each button shows the estimate you get by switching to it. Can you manufacture a",
            tags$b("5-point lead", style = "color:#333"), "for either candidate?"),
        uiOutput("buttons")
      )
    )
  )
)

server <- function(input, output, session) {

  st <- reactiveValues(s = SIENA, seen = key_of(SIENA),
                       best_c = row_of(SIENA), best_t = row_of(SIENA))

  # Record every specification visited, and the most extreme estimate on each side
  visit <- function(s) {
    s <- tidy(s)
    st$s <- s
    r <- row_of(s)
    st$seen <- union(st$seen, r$key)
    if (r$margin > st$best_c$margin) st$best_c <- r
    if (r$margin < st$best_t$margin) st$best_t <- r
  }

  for (g in GROUPS) local({
    g <- g
    opts <- names(CHOICES[[g]]$options)
    lapply(seq_along(opts), function(j) {
      observeEvent(input[[paste0("b_", g, "_", j)]], {
        s <- st$s; s[[g]] <- opts[j]; visit(s)
      }, ignoreInit = TRUE)
    })
  })
  observeEvent(input$reset, visit(SIENA))
  observeEvent(input$go_c, visit(unlist(st$best_c[GROUPS])))
  observeEvent(input$go_t, visit(unlist(st$best_t[GROUPS])))

  cur <- reactive(row_of(st$s))

  output$result <- renderUI({
    r <- cur()
    other <- 100 - r$clinton - r$trump
    tagList(
      div(class = "headline", style = paste0("color:", lead_col(r$margin)), lead_lab(r$margin)),
      div(class = "stack",
          div(style = sprintf("width:%.2f%%;background:%s", r$clinton, BLUE)),
          div(style = sprintf("width:%.2f%%;background:%s", other, GREY)),
          div(style = sprintf("width:%.2f%%;background:%s", r$trump, RED))),
      div(class = "shares",
          span(style = paste0("color:", BLUE), sprintf("Clinton %.1f%%", r$clinton)),
          span(style = "color:#888", sprintf("Other/undecided %.1f%%", other)),
          span(style = paste0("color:", RED), sprintf("Trump %.1f%%", r$trump))),
      div(class = "stats",
          "Effective sample size ", tags$b(sprintf("%.0f", r$ess)), " of 867",
          HTML(" &middot; "), "largest weight ", tags$b(sprintf("%.1f", r$max_w)), "x the average", br(),
          "Actual result: ", tags$b(style = paste0("color:", RED), lead_lab(TRUTH)),
          HTML(" &middot; "), "Siena published ", tags$b(style = paste0("color:", BLUE), lead_lab(row_of(SIENA)$margin)))
    )
  })

  output$hist <- renderUI(HTML(hist_svg(cur()$margin, mv$margin[match(st$seen, mv$key)])))

  output$records <- renderUI({
    div(class = "rec",
        sprintf("Specifications tried: %d of %d", length(st$seen), nrow(mv)), br(),
        "Biggest Clinton lead you've found: ",
        tags$b(style = paste0("color:", lead_col(st$best_c$margin)), lead_lab(st$best_c$margin)), " ",
        actionLink("go_c", "go back"), br(),
        "Biggest Trump lead you've found: ",
        tags$b(style = paste0("color:", lead_col(st$best_t$margin)), lead_lab(st$best_t$margin)), " ",
        actionLink("go_t", "go back"))
  })

  output$buttons <- renderUI({
    s <- st$s
    lapply(GROUPS, function(g) {
      ch <- CHOICES[[g]]
      opts <- names(ch$options)
      tagList(
        div(class = "topic", ch$title),
        lapply(seq_along(opts), function(j) {
          alt <- s; alt[[g]] <- opts[j]
          if (g == "race_x_college" && !can_interact(alt))
            return(tags$button(class = "btn-item", disabled = NA, ch$options[[j]],
                               span(class = "tag", "Weight race and education first")))
          m <- row_of(tidy(alt))$margin
          on <- identical(unname(s[[g]]), opts[j])
          tags$button(
            id = paste0("b_", g, "_", j),
            class = paste("btn-item action-button", if (on) "btn-on" else ""),
            ch$options[[j]],
            if (opts[j] == ch$siena) span(class = "siena", "Siena"),
            span(class = "tag", style = paste0("color:", lead_col(m)), lead_lab(m))
          )
        })
      )
    })
  })
}

shinyApp(ui, server)
