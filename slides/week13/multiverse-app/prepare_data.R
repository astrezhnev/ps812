# ---------------------------------------------------------------------------
# Precompute every specification in the week 13 "garden of forking weights"
# for the multiverse app. The app runs in the browser through shinylive, so
# rather than rake 867 respondents on every click it looks the answer up here.
#
# The grid and the raking reproduce the `multiverse` chunk in
# ../week13_survey_weighting.qmd exactly, so the app's estimates match the
# histogram on the slides. If you change one, change the other.
#
# Run from this folder:  Rscript prepare_data.R  (then Rscript build_app_qmd.R)
# ---------------------------------------------------------------------------

suppressMessages({
  library(tidyverse)
  library(survey)
})

poll <- read_csv("../data/fl_poll_2016.csv", show_col_types = FALSE) |>
  mutate(lv_prob        = (likely_self + turnout_score) / 2,      # Siena's likely-voter probability
         almost_certain = as.numeric(likely_q %in% c("Almost certain", "Already voted")),
         not_unlikely   = as.numeric(!(likely_q %in% c("Not very likely", "Not at all likely"))))
targets <- read_csv("../data/fl_targets.csv", show_col_types = FALSE)

poll_des <- svydesign(ids = ~1, weights = ~1, data = poll)
rake_to <- function(tgts) {
  r <- rake(poll_des, map(names(tgts), reformulate),
            imap(tgts, \(t, v) t |> transmute(!!v := level, Freq = nrow(poll) * pct / sum(pct))),
            control = list(maxit = 200, epsilon = 1e-6))
  weights(r) / mean(weights(r))
}
get_target <- function(src, univ, yr, v) {
  targets |> filter(source == src, universe == univ, year == yr, variable == v)
}
siena_vars <- c("gender", "age4", "race", "party_reg", "region", "turnout3")
L2 <- siena_vars |> set_names() |> map(\(v) get_target("L2 voter file", "Registered voters", 2016, v))
cps12 <- \(v, univ = "Registered voters") get_target("CPS", univ, 2012, v)

share <- function(vote, w, who) 100 * weighted.mean(vote == who, w)
ess <- function(w) sum(w)^2 / sum(w^2)

grid <- expand_grid(demog = c("Voter file", "CPS registered", "CPS citizens"),
                    region = c(FALSE, TRUE), party_reg = c(FALSE, TRUE), turnout = c(FALSE, TRUE),
                    race = c(FALSE, TRUE), educ = c("none", "college", "educ"),
                    race_x_college = c(FALSE, TRUE)) |>
  filter(!race_x_college | (race & educ != "none"))      # interact race with college only if weighting on both
multiverse <- grid |>
  mutate(w = pmap(list(demog, region, party_reg, turnout, race, educ, race_x_college),
                  \(demog, region, party_reg, turnout, race, educ, race_x_college) {
    univ <- if (demog == "CPS citizens") "Citizens 18+" else "Registered voters"
    t <- if (demog == "Voter file") L2[c("gender", "age4", "race")] else
      list(gender = cps12("gender", univ), age4 = cps12("age4", univ), race_self = cps12("race_self", univ))
    if (region)    t$region    <- L2$region
    if (party_reg) t$party_reg <- L2$party_reg
    if (turnout)   t$turnout3  <- L2$turnout3
    if (educ != "none") t[[educ]] <- cps12(educ, univ)
    if (!race | race_x_college) { t$race <- NULL; t$race_self <- NULL }
    if (race_x_college) {          # the joint race x college margin replaces race (and college degree)
      t$college <- NULL
      t$race_college <- cps12("race_college", univ)
    }
    rake_to(t)
  })) |>
  crossing(lv = c("almost_certain", "not_unlikely", "likely_self", "turnout_score", "lv_prob")) |>
  mutate(wl      = map2(w, lv, \(w, l) w * poll[[l]]),
         clinton = map_dbl(wl, \(w) share(poll$vote, w, "Clinton")),
         trump   = map_dbl(wl, \(w) share(poll$vote, w, "Trump")),
         margin  = clinton - trump,
         ess     = map_dbl(wl, ess),
         max_w   = map_dbl(wl, \(w) max(w / mean(w)))) |>
  select(-w, -wl) |>
  mutate(across(c(region, party_reg, turnout, race, race_x_college), as.integer),
         across(c(clinton, trump, margin, ess, max_w), \(x) round(x, 3)))

# Siena's own specification must reproduce its published estimate (Clinton
# +1.14; we rake to a tighter tolerance than Siena did, hence the slack)
siena <- multiverse |> filter(demog == "Voter file", region == 1, party_reg == 1, turnout == 1,
                              race == 1, educ == "none", race_x_college == 0, lv == "lv_prob")
stopifnot(nrow(multiverse) == 960, abs(siena$margin - 1.134) < 0.05)

write_csv(multiverse, "multiverse.csv")
cat("wrote multiverse.csv:", nrow(multiverse), "specifications, margins from",
    min(multiverse$margin), "to", max(multiverse$margin), "\n")
