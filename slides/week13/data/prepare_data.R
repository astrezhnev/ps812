# ---------------------------------------------------------------------------
# Build the data used in the week 13 slides on survey weighting.
#
# Running example: the New York Times Upshot/Siena College poll of Florida,
# September 10-14, 2016 (867 respondents). This is the poll whose raw data
# Nate Cohn gave to four other pollsters, who came back with four different
# results ("We Gave Four Good Pollsters the Same Raw Data. They Had Four
# Different Results," NYT Upshot, September 20, 2016).
#
# Source data (all public, downloaded by this script if not already present):
#   1. The Upshot's release of the respondent-level poll data
#      https://github.com/TheUpshot/2016-upshot-siena-polls
#      - nyt-siena-wave-one/fl-nyt-siena-0922.csv: the Florida poll, with
#        Siena's registered- and likely-voter weights
#      - upshot-siena-polls.csv: the same respondents stacked with later
#        waves, plus voter-file vote history matched after the election
#        (file_vt12, file_vt16: did the respondent vote in 2012 / 2016)
#      - nyt-siena-wave-one/florida.txt: the methodology statement, with the
#        L2 voter-file targets the poll was weighted to (hand-copied below)
#   2. Current Population Survey, November 2012 and 2016 Voting and
#      Registration Supplements (Census Bureau public-use files, ~13 MB
#      zipped / ~147 MB unzipped each)
#      https://www2.census.gov/programs-surveys/cps/datasets/20XX/supp/novXXpub.zip
#      Record layouts: https://www2.census.gov/programs-surveys/cps/techdocs/cpsnovXX.pdf
#
# Writes two small CSVs that live in the repository:
#   fl_poll_2016.csv  one row per respondent
#   fl_targets.csv    population targets from each source, in long format
#
# Run from this directory:
#   Rscript prepare_data.R
# ---------------------------------------------------------------------------

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(stringr)
  library(tidyr)
})

options(timeout = 600)
fetch <- function(url, dest) {
  if (!file.exists(dest)) download.file(url, dest, mode = "wb", quiet = TRUE)
  dest
}

upshot <- "https://raw.githubusercontent.com/TheUpshot/2016-upshot-siena-polls/master/"
invisible(fetch(paste0(upshot, "nyt-siena-wave-one/fl-nyt-siena-0922.csv"), "fl-nyt-siena-0922.csv"))
invisible(fetch(paste0(upshot, "upshot-siena-polls.csv"), "upshot-siena-polls.csv"))
for (y in c(12, 16)) {
  zip <- fetch(sprintf("https://www2.census.gov/programs-surveys/cps/datasets/20%d/supp/nov%dpub.zip", y, y),
               sprintf("nov%dpub.zip", y))
  if (!file.exists(sprintf("nov%dpub.dat", y))) unzip(zip)
}

# ---------------------------------------------------------------------------
# 1. The poll
# ---------------------------------------------------------------------------

fl <- read_csv("fl-nyt-siena-0922.csv", show_col_types = FALSE)

# The stacked file has the post-election voter-file match. Its Florida
# September rows are the same respondents in the same order (checked on age,
# and both weights match exactly)
hist <- read_csv("upshot-siena-polls.csv", show_col_types = FALSE) |>
  filter(poll_id == "Florida September")
stopifnot(nrow(hist) == nrow(fl), all(hist$file_age == fl$age),
          isTRUE(all.equal(hist$rvweight, fl$rv.weight)))

# Variable notes (from florida.txt):
#   q4        four-way presidential vote
#   gender3, age, race.st, party2, regionw, turnout.score come from the voter
#             file; educ, racer/hisp, partyid, likely/scale are self-reported
#   likelyyn  self-reported likely voter as documented: "almost certain" or
#             "very likely" to vote, or a 9 or 10 on the 1-10 scale
#   turnout.score  modeled probability of turnout (fit to 2012 turnout)
#   rv.weight Siena's registered-voter weight, raked to the L2 targets
#   lv.weight Siena's likely-voter weight: rv.weight times the average of a
#             self-report screen and turnout.score. The screen Siena actually
#             used is the 1-10 scale alone (9, 10 or don't know), not likelyyn:
#             38 respondents who said "almost certain"/"very likely" but gave
#             the scale 8 or lower count as unlikely. With that screen,
#             rv.weight * (screen + turnout.score) / 2 reproduces lv.weight to
#             within 5e-5 (checked below)
poll <- fl |>
  transmute(
    id      = row_number(),
    vote    = case_when(str_detect(q4, "Clinton") ~ "Clinton",
                        str_detect(q4, "Trump")   ~ "Trump",
                        str_detect(q4, "Johnson") ~ "Johnson",
                        str_detect(q4, "Stein")   ~ "Stein",
                        str_detect(q4, "Someone else") ~ "Other",
                        str_detect(q4, "Won't vote")   ~ "Won't vote",
                        TRUE ~ "Undecided"),
    # voter-file variables
    gender  = if_else(gender3 == "Female", "Female", "Male"),
    age     = as.integer(age),
    age4    = as.character(agew),
    race    = race.st,                                    # White, Black, Hispanic, Other
    party_reg = recode(partyw, Democratic = "Democrat", Republican = "Republican",
                       Other = "Other"),
    region  = regionw,
    turnout_score = round(turnout.score, 4),
    turnout3 = recode(turnout3, High = "High (>85%)", Middle = "Middle (50-85%)",
                      Low = "Low (<50%)"),
    voted12 = as.integer(hist$file_vt12),
    voted16 = as.integer(hist$file_vt16),                 # known only after the election
    # self-reported variables. The 12 who refuse education go with the
    # largest category, HS or less; the 28 who refuse race fall back on the
    # voter file
    race_self = case_when(hisp == "Yes" ~ "Hispanic",
                          racer == "Caucasian/White" ~ "White",
                          racer == "African American/Black" ~ "Black",
                          racer == "[DO NOT READ] Refused" ~ race.st,
                          TRUE ~ "Other"),
    educ    = case_when(educ %in% c("Grade school", "High school", "[DO NOT READ] Refused") ~ "HS or less",
                        educ == "Some college or trade school" ~ "Some college",
                        educ == "Bachelors' degree" ~ "Bachelor's",
                        TRUE ~ "Postgrad"),
    college = if_else(educ %in% c("Bachelor's", "Postgrad"), "College grad", "No degree"),
    # Hispanic respondents were asked their origin (in the stacked file only)
    hisp_origin = case_when(race_self != "Hispanic" ~ "Not Hispanic",
                            hist$cuban %in% "Cuban" ~ "Cuban",
                            hist$cuban %in% "Puerto Rican" ~ "Puerto Rican",
                            TRUE ~ "Other Hispanic"),
    race_college = paste(if_else(race_self == "White", "White", "Nonwhite"),
                         if_else(college == "College grad", "college grad", "no degree"), sep = ", "),
    party_id = case_when(partyid == "Democrat" ~ "Democrat",
                         partyid == "Republican" ~ "Republican",
                         TRUE ~ "Independent/Other"),
    likely_self = as.integer(scale %in% c("Nine", "Ten (definitely will vote)",
                                          "[DO NOT READ] Don't know/No opinion")),
    likely_q = recode(likely, "[DO NOT READ] Don't know/Refused" = "Don't know",
                      "Already voted by mail" = "Already voted"),  # raw answer, for other screens
    # Siena's weights
    siena_rv_weight = round(rv.weight, 5),
    siena_lv_weight = round(lv.weight, 5)
  )

stopifnot(max(abs(poll$siena_rv_weight * (poll$likely_self + poll$turnout_score) / 2 -
                  poll$siena_lv_weight)) < 1e-4)

write_csv(poll, "fl_poll_2016.csv")
cat("Wrote", nrow(poll), "rows to fl_poll_2016.csv\n")

# ---------------------------------------------------------------------------
# 2. Targets
# ---------------------------------------------------------------------------

# (a) L2 voter file, active registered voters in Florida: the targets Siena
# raked to. florida.txt publishes them only to the nearest point, and its
# region column (21/24/20/27/8) doesn't match what the weights were raked to.
# Raking matches the targets exactly, so the exact targets are the weighted
# margins of rv.weight; they come out on a 0.1-point grid (Siena's targets
# had one decimal). Re-raking to these reproduces rv.weight to within 1e-5,
# as Cohn's nc-replication.R does for North Carolina
l2 <- tribble(
  ~variable,   ~level,              ~pct,
  "gender",    "Female",            53.9,
  "gender",    "Male",              46.1,
  "age4",      "18 to 29",          15.8,
  "age4",      "30 to 44",          20.3,
  "age4",      "45 to 64",          35.2,
  "age4",      "65+",               28.7,
  "party_reg", "Democrat",          38.1,
  "party_reg", "Republican",        36.1,
  "party_reg", "Other",             25.8,
  "race",      "White",             65.4,
  "race",      "Black",             13.2,
  "race",      "Hispanic",          15.2,
  "race",      "Other",              6.2,
  "region",    "Bay Area",          20.5,
  "region",    "Central",           25.3,
  "region",    "North/Panhandle",   18.5,
  "region",    "Southeast",         27.3,
  "region",    "Southwest",          8.4,
  "turnout3",  "High (>85%)",       53.8,
  "turnout3",  "Middle (50-85%)",   27.0,
  "turnout3",  "Low (<50%)",        19.2
) |> mutate(source = "L2 voter file", universe = "Registered voters", year = 2016)

for (v in unique(l2$variable)) {
  t <- l2 |> filter(variable == v)
  got <- 100 * tapply(poll$siena_rv_weight, poll[[v]], sum)[t$level] / sum(poll$siena_rv_weight)
  stopifnot(max(abs(got - t$pct)) < 0.01)
}

# (b) CPS November supplements, Florida citizens 18+. Column positions from
# the record layouts; PWSSWGT is the person weight (4 implied decimals; the
# supplement has no weight of its own). PES1 = 1 voted; PES2 = 1 registered
# (asked of non-voters). Nonresponse to PES1 counts as not voting, as in the
# Census Bureau's own tables
cps_cols <- fwf_cols(gestfips = c(93, 94), prtage = c(122, 123), pesex = c(129, 130),
                     peeduca = c(137, 138), ptdtrace = c(139, 140), prdthsp = c(141, 142),
                     pehspnon = c(157, 158),
                     prpertyp = c(161, 162), prcitshp = c(172, 173),
                     pwsswgt = c(613, 622), pes1 = c(951, 952), pes2 = c(953, 954))
read_cps <- function(y) {
  read_fwf(sprintf("nov%dpub.dat", y %% 100), cps_cols, col_types = cols(.default = "d")) |>
    filter(gestfips == 12, prpertyp == 2, prtage >= 18, prcitshp %in% 1:4) |>
    transmute(
      year = y, wt = pwsswgt / 1e4,
      voted = pes1 == 1, registered = pes1 == 1 | pes2 == 1,
      gender = if_else(pesex == 1, "Male", "Female"),
      age4 = as.character(cut(prtage, c(17, 29, 44, 64, Inf),
                              labels = c("18 to 29", "30 to 44", "45 to 64", "65+"))),
      race_self = case_when(pehspnon == 1 ~ "Hispanic", ptdtrace == 1 ~ "White",
                            ptdtrace == 2 ~ "Black", TRUE ~ "Other"),
      educ = case_when(peeduca <= 39 ~ "HS or less", peeduca <= 42 ~ "Some college",
                       peeduca == 43 ~ "Bachelor's", TRUE ~ "Postgrad"),
      college = if_else(peeduca >= 43, "College grad", "No degree"),
      # PRDTHSP: 2 Puerto Rican, 3 Cuban (asked of Hispanics)
      hisp_origin = case_when(pehspnon != 1 ~ "Not Hispanic", prdthsp == 3 ~ "Cuban",
                              prdthsp == 2 ~ "Puerto Rican", TRUE ~ "Other Hispanic"),
      race_college = paste(if_else(race_self == "White", "White", "Nonwhite"),
                           if_else(peeduca >= 43, "college grad", "no degree"), sep = ", "),
      # one joint distribution, for the slides on raking vs. post-stratification
      gender_educ = paste(gender, educ, sep = " x "))
}
cps <- bind_rows(read_cps(2012), read_cps(2016))

cps_targets <- bind_rows(
  cps |> mutate(universe = "Citizens 18+"),
  cps |> filter(registered) |> mutate(universe = "Registered voters"),
  cps |> filter(voted) |> mutate(universe = "Voters")
) |>
  pivot_longer(c(gender, age4, race_self, hisp_origin, educ, college, race_college, gender_educ), names_to = "variable", values_to = "level") |>
  group_by(year, universe, variable, level) |>
  summarise(w = sum(wt), .groups = "drop_last") |>
  mutate(pct = 100 * w / sum(w)) |>
  ungroup() |>
  select(-w) |>
  mutate(source = "CPS")

targets <- bind_rows(l2, cps_targets) |>
  mutate(pct = round(pct, 2)) |>
  select(source, universe, year, variable, level, pct) |>
  arrange(source, universe, year, variable, level)

write_csv(targets, "fl_targets.csv")
cat("Wrote", nrow(targets), "rows to fl_targets.csv\n")
