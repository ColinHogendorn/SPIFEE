# SPIFEE

\## SPIFEE Workflow



!\[SPIFEE analysis workflow](docs/SPIFEE\_Workflow.png)



**Signal Processing and Integrated FEature Extraction (SPIFEE)**

SPIFEE is a MATLAB-based pipeline for extracting and characterizing dynamic features from single-cell fluorescence time-series data. The pipeline processes raw signals to identify peaks and quantify properties such as peak height, location, width, prominence, frequency, duration, and area under the curve (AUC). Building on these features, SPIFEE performs downstream statistical analysis, visualization, and clustering to uncover patterns in signaling behavior across cells and experimental conditions.

SPIFEE is designed to support systematic and reproducible analysis of biological signaling dynamics through both a graphical user interface (GUI) and MATLAB scripts.

## Key features

* **Signal processing:** Missing-data handling, signal smoothing, and normalization.
* **Feature extraction:** Automated peak detection and quantification of signal and peak properties.
* **Statistical analysis:** Comparison of features across experimental conditions, including multiple-comparison correction.
* **Clustering:** Whole-trajectory and peak-event-level clustering, with tools for evaluating the number of clusters.
* **Visualization:** Average traces, heatmaps, feature distributions, and cluster summaries.
* **Reproducible analysis:** Example datasets and demonstration scripts for exploring the pipeline and reproducing selected analyses.

## Requirements

* [MATLAB](https://www.mathworks.com/products/matlab.html) R2023a or later
* [Signal Processing Toolbox](https://www.mathworks.com/products/signal.html)
* [Statistics and Machine Learning Toolbox](https://www.mathworks.com/products/statistics.html)

SPIFEE has been tested using MATLAB R2023a and R2025b on Windows 11.

## Getting started

1. Download SPIFEE from the [Releases page](https://github.com/ColinHogendorn/SPIFEE/releases), if a versioned release is available, or select **Code > Download ZIP** on the repository page.
2. Extract the downloaded archive to a local folder.
3. Open MATLAB and navigate to the extracted SPIFEE folder.
4. Follow the QuickStart guide in the [documentation](docs/) to launch the GUI or run an example analysis.

## Documentation and demonstrations

|Resource|Description|
|-|-|
|[Documentation](docs/)|QuickStart guide and supporting documentation.|
|[Demonstrations](Demo/)|Example datasets and scripts for exploring SPIFEE's capabilities.|
|[SPIFEE source code](SPIFEE_Main/)|Core pipeline and analysis functions.|

For new users, we recommend starting with the QuickStart guide and the included example analysis before applying SPIFEE to your own data.

## Version history

See the [changelog](CHANGELOG.md) for major software updates and the [Releases page](https://github.com/ColinHogendorn/SPIFEE/releases) for versioned downloads.

For reproducibility, record the SPIFEE version or Git commit and analysis settings used in your study.

## Citation

If you use SPIFEE in your research, please cite:

Hogendorn, C., Aragon, I. R., Dallon, S., \& Batchelor, E. (2026). SPIFEE - A pipeline for analyzing traces of live-cell fluorescence microscopy data. *bioRxiv*, 2026.05.06.723263. [https://doi.org/10.64898/2026.05.06.723263](https://doi.org/10.64898/2026.05.06.723263)

## Contact

For questions, feedback, or bug reports, please open a [GitHub issue](https://github.com/ColinHogendorn/SPIFEE/issues) or contact Colin Hogendorn at [cfhogendorn@gmail.com](mailto:cfhogendorn@gmail.com).

## License

SPIFEE is distributed under the [MIT License](LICENSE.txt). The software may be used, modified, and distributed for academic and commercial purposes in accordance with the license terms.

