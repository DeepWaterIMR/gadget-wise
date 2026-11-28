## ---------------------------
##
## Script name: Retrospective analysis
##
## Purpose of script: Peel years off the end of the model and refit (retro_peels peels), then plot
## the retro and compute Mohn's rho (gadgetutils::mohnrho).
##
## NB: Do not peel only with the g3a_time retro_years parameter. surveyindices_log computes its nll
## at the final observation, so the likelihood data must be truncated to the peeled terminal year
## and each peel compiled with them. This script rebuilds the likelihood for each peel.
##
## Creates: retro_fit, retro/ tables, figures/Retro_*.png
##
## ---------------------------

dir.create(file.path(base_dir, "retro"), showWarnings = FALSE)

## Each peel starts from the full-model estimates when the model has been optimised
## (08_optimise.R), else from the initial parameters with the reweighted weights if available.
## Starting at the optimum shortens each fit and makes a peel that wanders off easier to spot.
retro_start <- init_retro_param
if (exists("iter_param")) {
  sw <- intersect(weight_switches(iter_param), retro_start$switch)
  retro_start[sw, "value"] <- iter_param[sw, "value"]
}
if (exists("optim_param")) {
  common <- intersect(retro_start$switch, optim_param$switch)
  retro_start[common, "value"] <- optim_param[common, "value"]
}

base_objects <- list(model_params = model_params, time_actions = time_actions, survey_indices = survey_indices)
data_names <- ls(pattern = "_(ldist|aldist|matp)$")
base_data <- mget(data_names)

truncate_years <- function(x, terminal_year) {
  if (is.data.frame(x) && "year" %in% names(x)) filter(x, year <= terminal_year) else x
}

## Building the peels overwrites global objects (model_params, time_actions, the likelihood data).
## restore_full_data() puts the full-data objects back, also when a peel fails to build.
restore_full_data <- function() {
  model_params <<- base_objects$model_params
  time_actions <<- base_objects$time_actions
  survey_indices <<- base_objects$survey_indices
  list2env(base_data, envir = globalenv())
  source("05_likelihood.R", local = FALSE)
}

retro_models <- tryCatch(lapply(0:retro_peels, function(peel) {
  terminal_year <- max(base_objects$model_params$year_range) - peel
  model_params <<- base_objects$model_params
  model_params$peel <<- peel
  model_params$year_range <<- model_params$year_range[model_params$year_range <= terminal_year]
  time_actions <<- list(g3a_time(min(model_params$year_range), terminal_year, step_lengths = model_params$step_lengths), list())
  list2env(lapply(base_data, truncate_years, terminal_year = terminal_year), envir = globalenv())
  survey_indices <<- lapply(base_objects$survey_indices, truncate_years, terminal_year = terminal_year)

  source("05_likelihood.R", local = FALSE)
  retro_actions <- c(time_actions, stock_actions, fleet_actions, likelihood_actions)
  m <- g3_to_tmb(c(retro_actions, list(
    if (force_bound_params) g3l_bounds_penalty(retro_actions, weight = 1e6) else NULL,
    g3a_report_detail(retro_actions)
  )))
  tpl <- attr(m, "parameter_template")
  p <- retro_start[match(tpl$switch, retro_start$switch), ]
  if (anyNA(p$switch)) stop("Retro peel ", peel, " has parameters missing from init_retro_param")
  list(peel = peel, model = m, param = p)
}), finally = restore_full_data())

retro_list <- parallel::mclapply(retro_models, function(r) {
  try({
    p <- g3_optim(r$model, r$param, use_parscale = TRUE, method = "BFGS", control = list(maxit = maxit))
    list(peel = r$peel, param = p, fit = g3_fit(r$model, p))
  }, silent = TRUE)
}, mc.cores = min(ncores, length(retro_models)))

## Drop failed peels (mclapply returns errors as try-error objects); the base run must succeed
failed <- vapply(retro_list, function(k) inherits(k, "try-error") || is.null(k$fit), logical(1))
if (failed[1]) stop("The unpeeled retro run failed: ", as.character(retro_list[[1]]))
if (any(failed)) {
  warning("Retro peels failed and are left out of Mohn's rho: ",
          paste(vapply(retro_models[failed], function(r) r$peel, numeric(1)), collapse = ", "))
}
retro_list <- retro_list[!failed]

save(retro_list, file = file.path(base_dir, "retro/Retro parameters and fit.rda"), compress = "xz")

retro_fit <- lapply(retro_list, function(k) k$fit)
rho <- gadgetutils::mohnrho(retro_fit[[1]], retro_fit[-1])
write.csv(rho, file.path(base_dir, "retro/Mohns rho.csv"), row.names = FALSE)

ggsave(file.path(base_dir, "figures/Retro_model_biomass.png"),
  plot = gadgetplots::plot_retro(retro_fit),
  width = pagewidth, height = pagewidth * 0.7, units = "mm", dpi = 300, bg = "white"
)
