# Multiverse widget (week 13)

An R Shiny app for the "garden of forking weights" in the week 13 slides.
Students pick how to weight the Upshot/Siena Florida poll (September 2016),
covering the eight choices in the slides' multiverse:

- which targets to use for gender, age and race
- race
- education
- whether race and college degree are weighted separately or interacted (race x college)
- party registration
- region
- turnout score
- the likely-voter definition: "almost certain", all but "unlikely", the self-reported scale, the turnout score, or the average of the last two (Siena)

The app shows the resulting Clinton - Trump margin among likely voters. It
opens on Siena's own choices (Clinton +1.1). Each button shows the estimate
you would get by switching to it, and the app keeps a record of the biggest
lead found for each candidate, so students can try to "p-hack" a 5-point lead
either way.

It runs **in the browser** through [shinylive](https://posit-dev.github.io/r-shinylive/),
compiled to WebAssembly, so it needs no Shiny server.

## Files

| File | Role |
| --- | --- |
| `app.R` | The app itself. **Edit this.** |
| `multiverse.csv` | All 960 specifications: choices, Clinton/Trump shares, margin, effective n, largest weight. |
| `prepare_data.R` | Rebuilds `multiverse.csv` from `../data/`. It reproduces the deck's `multiverse` chunk, so keep the two in sync. |
| `build_app_qmd.R` | Regenerates `../multiverse_app.qmd` from the files above. |

## Workflow

```sh
Rscript prepare_data.R      # only if the data or the grid change
Rscript build_app_qmd.R
quarto render ../multiverse_app.qmd
```

`multiverse_app.qmd` is **generated**, so don't edit it by hand.
