# Changelog

This file documents major changes to SPIFEE. Minor internal edits may not be listed. See the [GitHub Releases page](https://github.com/ColinHogendorn/SPIFEE/releases) for versioned software distributions.

## \[Unreleased] - Planned v1.0.0

Major update to SPIFEE accompanying the STAR Protocols submission, with an emphasis on reproducibility, usability, and maintainability.

### Added

* Peak-event-level clustering as an alternative to whole-trajectory clustering.
* Violin plots for visualizing distributions of extracted features across experimental conditions.
* Simplified demonstration scripts for reproducing selected manuscript analyses.

### Changed

* Refactored the pipeline into modular data loading, signal processing, feature extraction, and downstream analysis stages.
* Consolidated overlapping utility functions and simplified the organization of the codebase.
* Standardized temporal feature measurements to hours and frequency to inverse hours (h^-1).
* Updated the frequency calculation to use the number of intervals between detected peaks over the observation time, rather than the raw peak count.
* Updated statistical analysis and multiple-comparison correction workflows, including Benjamini-Hochberg correction.
* Updated clustering outputs and condition-level cluster composition summaries.
* Updated documentation, example workflows, and code comments to improve usability and reproducibility.

### Compatibility and reproducibility

* The refactored pipeline changes the organization of internal functions and may require updates to scripts written for earlier versions.
* Feature values and downstream results may differ from earlier versions because of changes to feature calculations, units, and analysis workflows. Record the software version and settings used when reporting results.
* The Statistics and Machine Learning Toolbox is listed alongside the Signal Processing Toolbox as a required dependency.

## Earlier public version - bioRxiv preprint

* Initial public MATLAB implementation of SPIFEE for fluorescence time-series analysis.
* Graphical user interface, automated signal processing and feature extraction, statistical comparison, and clustering.
* Example data and supporting documentation.

Associated preprint: [SPIFEE - A pipeline for analyzing traces of live-cell fluorescence microscopy data](https://doi.org/10.64898/2026.05.06.723263).

