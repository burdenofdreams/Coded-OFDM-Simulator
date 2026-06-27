%% Unified Coded OFDM Project Simulator
% Mohammad Ossama 202201025 | Ammar Ahmed | Abdulrahman Amr
%
% One integrated framework covering all three stages:
%   Stage 1 - Single carrier, flat Rayleigh fading, uncoded
%   Stage 2 - OFDM, flat Rayleigh fading, uncoded
%   Stage 3 - OFDM, frequency-selective fading, convolutional coding
%
% Signal flow: Bits → [Conv. Encoder] → QAM → [OFDM mod] → Channel → AWGN
%              → [OFDM demod] → QAM demod → [Viterbi] → BER

clc; clear; close all;

%% ============================================================
%%                  LIVE DEMO USER INPUTS
%% ============================================================
fprintf('\n====================================================\n');
fprintf('       Coded OFDM Simulation - Live Demo\n');
fprintf('====================================================\n');
fprintf('Please select a scenario to test:\n');
fprintf('  1 = Base curve (Stage 1 vs Stage 2 vs Stage 3)\n');
fprintf('  2 = Modulation comparison (QPSK vs 16QAM vs 64QAM)\n');
fprintf('  3 = Coding comparison (Uncoded vs different Convolutional Encoders)\n');
fprintf('  4 = Delay spread comparison (1us vs 3us vs 7us)\n');
fprintf('  5 = Custom Demo (Manually pick every parameter)\n');
scenario_selector = input('\nEnter your choice (1, 2, 3, 4, or 5): ');

if ~ismember(scenario_selector, [1, 2, 3, 4, 5])
    fprintf('Invalid choice. Defaulting to Scenario 1.\n');
    scenario_selector = 1;
end

fprintf('\n----------------------------------------------------\n');
num_iter = input('Enter number of iterations: ');
if isempty(num_iter) || num_iter <= 0
    num_iter = 500;
end
fprintf('====================================================\n\n');

%% Shared Simulation Parameters
% All scenario curves start from this base; each curve overrides only what it needs.
base = struct();
base.EbNo_range             = 0:3:30;       % Eb/No sweep in dB (x-axis)
base.NumberIterations       = num_iter;      % Monte Carlo frames per Eb/No point
base.NumberSymbolsIteration = 1000;          % Symbols per frame (Stage 1 only)
base.ModulationOrder        = 4;             % 4=QPSK, 16=16QAM, 64=64QAM
base.N_Subcarriers          = 512;           % Total FFT size (includes guard subcarriers)
base.N_DataSubcarriers      = 300;           % Subcarriers carrying actual data
base.N_OFDMsymbols          = 7;             % OFDM symbols per transmitted block
base.SamplingRate           = 7.68e6;        % System sampling rate (Hz), LTE-standard
base.CP_length              = 4.7e-6;        % Cyclic prefix duration (s); must exceed max delay spread
base.MaxDelaySpread         = 3e-6;          % Max channel delay spread (s) for selective channel
base.constraint_length      = 7;             % Convolutional encoder memory depth K
base.Generator_polynomial   = [171 133];     % Octal generator polys; numel = number of outputs/bit → rate = 1/numel
base.is_ofdm                = true;          % true=OFDM, false=single carrier
base.is_coded               = false;         % true=convolutional coding enabled
base.channel_type           = "flat";        % "flat"=single tap, "selective"=multi-tap

%% Configuration Routing
if scenario_selector == 5
    % Manual mode: user overrides each field interactively
    disp('--- Custom Parameter Selection ---');
    ofdm_in = input('Use OFDM? (1 for Yes, 0 for Single Carrier): ');
    base.is_ofdm = (ofdm_in == 1);
    chan_in = input('Channel Type (1 for Flat, 2 for Selective): ');
    if chan_in == 2; base.channel_type = "selective"; else; base.channel_type = "flat"; end
    code_in = input('Use Convolutional Coding? (1 for Yes, 0 for No): ');
    base.is_coded = (code_in == 1);
    base.ModulationOrder = input('Modulation Order (e.g., 4, 16, 64): ');
    if base.channel_type == "selective"
        ds_in = input('Delay Spread in microseconds (e.g., 1, 3, 7): ');
        base.MaxDelaySpread = ds_in * 1e-6;
    end
    base.curve_label = sprintf('Custom: M=%d, OFDM=%d, Coded=%d, Chan=%s', ...
        base.ModulationOrder, base.is_ofdm, base.is_coded, base.channel_type);
    curveConfigs = base;
    plotTitle = 'Custom Configuration Result';
else
    [curveConfigs, plotTitle] = build_scenario_configs(scenario_selector, base);
end

%% Run Selected Scenario
figure; hold on; grid on;

for curveIdx = 1:numel(curveConfigs)
    cfg = curveConfigs(curveIdx);
    rng('default');   % same seed per curve → fair statistical comparison
    [EbNo_used, BER] = simulate_ber(cfg);
    semilogy(EbNo_used, BER, 'o-', 'LineWidth', 1.8, 'DisplayName', cfg.curve_label);
end

set(gca, 'YScale', 'log');
xlabel('Eb/No (dB)'); ylabel('BER'); title(plotTitle);
legend('show', 'Location', 'southwest');


%% ============================ Local Functions ============================

function [curveConfigs, plotTitle] = build_scenario_configs(scenario_selector, base)
% Returns an array of config structs (one per BER curve) for the chosen scenario.
    switch scenario_selector
        case 1
            % Stage 1 vs 2 vs 3: shows the effect of adding OFDM then coding
            plotTitle = 'Base Comparison: Stage 1 vs Stage 2 vs Stage 3';

            c1 = base; c1.is_ofdm = false; c1.is_coded = false; c1.channel_type = "flat";
            c1.curve_label = 'Stage 1: Single Carrier, Uncoded, Flat, QPSK';

            c2 = base; c2.is_ofdm = true;  c2.is_coded = false; c2.channel_type = "flat";
            c2.curve_label = 'Stage 2: OFDM, Uncoded, Flat, QPSK';

            % Stage 3 adds coding gain (BER shifts left) and handles frequency selectivity
            c3 = base; c3.is_ofdm = true;  c3.is_coded = true;  c3.channel_type = "selective";
            c3.curve_label = 'Stage 3: OFDM, Coded, Selective, QPSK';

            curveConfigs = [c1 c2 c3];

        case 2
            % Higher modulation order = more bits/symbol but worse noise robustness
            plotTitle = 'Modulation Comparison: OFDM Uncoded Flat Channel';
            mods = [4 16 64];
            curveConfigs = repmat(base, 1, numel(mods));
            for k = 1:numel(mods)
                curveConfigs(k).is_ofdm = true; curveConfigs(k).is_coded = false;
                curveConfigs(k).channel_type = "flat";
                curveConfigs(k).ModulationOrder = mods(k);
                curveConfigs(k).curve_label = sprintf('M = %d', mods(k));
            end

        case 3
            % Stronger code (higher K, more polynomials) → more coding gain, lower rate
            plotTitle = 'Coding Comparison: OFDM Selective Channel';

            c1 = base; c1.is_ofdm = true; c1.is_coded = false; c1.channel_type = "selective";
            c1.curve_label = 'Uncoded';

            c2 = base; c2.is_ofdm = true; c2.is_coded = true; c2.channel_type = "selective";
            c2.constraint_length = 3; c2.Generator_polynomial = [7 5];   % rate 1/2, K=3
            c2.curve_label = 'Coded: K=3, G=[7 5]';

            c3 = base; c3.is_ofdm = true; c3.is_coded = true; c3.channel_type = "selective";
            c3.constraint_length = 7; c3.Generator_polynomial = [171 133]; % rate 1/2, K=7 (NASA standard)
            c3.curve_label = 'Coded: K=7, G=[171 133]';

            c4 = base; c4.is_ofdm = true; c4.is_coded = true; c4.channel_type = "selective";
            c4.constraint_length = 7; c4.Generator_polynomial = [171 133 165]; % rate 1/3, K=7
            c4.curve_label = 'Coded: K=7, G=[171 133 165]';

            curveConfigs = [c1 c2 c3 c4];

        case 4
            % Larger delay spread → more paths → deeper frequency-selective fading nulls
            % CP > delay spread keeps ISI zero; coding helps recover faded subcarriers
            plotTitle = 'Delay Spread Comparison: OFDM Coded Selective Channel';
            delays = [1e-6 3e-6 7e-6];
            curveConfigs = repmat(base, 1, numel(delays));
            for k = 1:numel(delays)
                curveConfigs(k).is_ofdm = true; curveConfigs(k).is_coded = true;
                curveConfigs(k).channel_type = "selective";
                curveConfigs(k).MaxDelaySpread = delays(k);
                curveConfigs(k).curve_label = sprintf('Delay = %.0f us', delays(k)*1e6);
            end

        otherwise
            error('scenario_selector must be 1, 2, 3, or 4.');
    end
end


function [EbNo_used, BER] = simulate_ber(cfg)
% Monte Carlo BER simulation for one configuration.
% Outer loop: Eb/No points. Inner loop: independent channel realizations.
% Early stop: if zero errors at some Eb/No, BER is at noise floor → no need to continue.
    cfg = derive_parameters(cfg);
    BER = [];

    for EbNo = cfg.EbNo_range
        totalErrors = 0;

        for iteration = 1:cfg.NumberIterations
            if mod(iteration, 1000) == 0
                fprintf('Curve: %s | EbNo = %d dB | Iteration = %d\n', cfg.curve_label, EbNo, iteration);
            end

            [txBits, txSignal, channel] = transmitter(cfg);
            fadedSignal = apply_channel(txSignal, channel, cfg);

            % Complex AWGN: each component ~ N(0, N0/2) → total noise power = N0
            N0 = compute_noise_psd(EbNo, cfg);
            noise = sqrt(N0/2) * (randn(size(fadedSignal)) + 1i*randn(size(fadedSignal)));
            rxSignal = fadedSignal + noise;

            rxBits = receiver(rxSignal, channel, cfg);
            totalErrors = totalErrors + sum(txBits ~= rxBits);
        end

        BER(end+1) = totalErrors / (cfg.N_source_bits * cfg.NumberIterations); %#ok<AGROW>
        if totalErrors == 0; break; end
    end

    EbNo_used = cfg.EbNo_range(1:numel(BER));
end


function cfg = derive_parameters(cfg)
% Computes all derived fields from base parameters (bit counts, CP samples, etc.)
    cfg.BitsPerSymbol = log2(cfg.ModulationOrder);

    if cfg.is_ofdm
        % CP in samples: must be >= delay spread in samples to absorb multipath (avoid ISI)
        cfg.CP_length_samples = floor(cfg.SamplingRate * cfg.CP_length);

        % Guard subcarriers split equally each side; they carry zeros (no data)
        cfg.GuardSide = (cfg.N_Subcarriers - cfg.N_DataSubcarriers) / 2;

        % Total coded bits to fill one OFDM frame
        cfg.N_payload_coded_bits = cfg.N_DataSubcarriers * cfg.N_OFDMsymbols * cfg.BitsPerSymbol;

        if cfg.is_coded
            % rate = 1/numel(poly): encoder outputs numel(poly) bits per input bit
            cfg.code_rate    = 1 / numel(cfg.Generator_polynomial);
            cfg.N_source_bits = cfg.N_payload_coded_bits * cfg.code_rate;
        else
            cfg.code_rate    = 1;
            cfg.N_source_bits = cfg.N_payload_coded_bits;
        end
    else
        % Single carrier: no CP, no guard bands, no coding
        cfg.CP_length_samples = 0;
        cfg.GuardSide         = 0;
        cfg.code_rate         = 1;
        cfg.N_source_bits     = cfg.NumberSymbolsIteration * cfg.BitsPerSymbol;
    end

    cfg.N_source_bits = round(cfg.N_source_bits);
end


function [sourceBits, txSignal, channel] = transmitter(cfg)
% Generates one frame: random bits → [encode] → QAM → [OFDM] → channel tap.
    sourceBits = randi([0 1], cfg.N_source_bits, 1);

    if cfg.is_coded
        % convenc expands each bit into numel(poly) coded bits using the trellis
        trellis   = poly2trellis(cfg.constraint_length, cfg.Generator_polynomial);
        codedBits = convenc(sourceBits, trellis);
    else
        codedBits = sourceBits;
    end

    % UnitAveragePower=true normalises constellation so mean symbol energy = 1,
    % keeping Eb/No calculations consistent regardless of modulation order.
    symbols = qammod(codedBits, cfg.ModulationOrder, 'InputType', 'bit', 'UnitAveragePower', true);

    if cfg.is_ofdm
        txSignal = ofdm_modulator(symbols, cfg);
    else
        txSignal = symbols;
    end

    % Block fading: one channel realization per frame (constant during the frame)
    if cfg.channel_type == "flat"
        % Single complex Gaussian tap h ~ CN(0,1); |h| is Rayleigh-distributed
        channel = (1/sqrt(2)) * (randn + 1i*randn);
    else
        % L independent taps, each ~ CN(0, 1/L) → total channel power = 1
        % L = ceil(delay_spread × Fs) determines the frequency selectivity depth
        nPaths  = max(1, ceil(cfg.SamplingRate * cfg.MaxDelaySpread));
        channel = (1/sqrt(2*nPaths)) * (randn(1, nPaths) + 1i*randn(1, nPaths));
    end
end


function txSignal = ofdm_modulator(symbols, cfg)
% S/P → zero-pad guard bands → IFFT → prepend CP → P/S
    % S/P: each column = frequency-domain data for one OFDM symbol
    symbolsParallel = reshape(symbols, cfg.N_DataSubcarriers, cfg.N_OFDMsymbols);

    % Insert guard subcarriers (zeros) above and below data → [N_Subcarriers x N_OFDM]
    inputIFFT = [zeros(cfg.GuardSide, cfg.N_OFDMsymbols);
                 symbolsParallel;
                 zeros(cfg.GuardSide, cfg.N_OFDMsymbols)];

    % IFFT column-wise: frequency → time domain.
    % MATLAB ifft scales by 1/N_Subcarriers → symbol energy reduced by N_sub.
    % Noise power is compensated for this scaling in compute_noise_psd.
    outIFFT = ifft(inputIFFT, cfg.N_Subcarriers, 1);

    % Cyclic Prefix: copy tail samples to the front of each symbol.
    % CP length > delay spread → converts linear channel convolution to circular
    % → equalization reduces to one complex division per subcarrier.
    cp = outIFFT(end-cfg.CP_length_samples+1:end, :);
    ofdmSymbols = [cp; outIFFT];

    % P/S: flatten to 1D waveform
    txSignal = reshape(ofdmSymbols, 1, []);
end


function fadedSignal = apply_channel(txSignal, channel, cfg)
% Flat: scalar multiply. Selective: linear convolution (adds L-1 tail samples).
    if cfg.channel_type == "flat"
        fadedSignal = channel .* txSignal;
    else
        fadedSignal = conv(txSignal, channel);
    end
end


function rxBits = receiver(rxSignal, channel, cfg)
% OFDM demod (or single-carrier ZF) → QAM demod → [Viterbi decode]
    if cfg.is_ofdm
        rxSymbols = ofdm_demodulator(rxSignal, channel, cfg);
    else
        % Single-carrier ZF: divide by scalar h to undo flat fading
        rxSymbols = rxSignal ./ channel;
    end

    rxBitsDemod = qamdemod(rxSymbols, cfg.ModulationOrder, 'OutputType', 'bit', 'UnitAveragePower', true);
    rxBitsDemod = rxBitsDemod(:);

    if cfg.is_coded
        trellis   = poly2trellis(cfg.constraint_length, cfg.Generator_polynomial);
        traceback = 5 * cfg.constraint_length;  % rule of thumb: 5K ensures trellis is well-flushed
        rxBits    = vitdec(rxBitsDemod, trellis, traceback, 'trunc', 'hard');
        rxBits    = rxBits(1:cfg.N_source_bits);
    else
        rxBits = rxBitsDemod(1:cfg.N_source_bits);
    end
end


function rxSymbols = ofdm_demodulator(rxSignal, channel, cfg)
% P/S → remove CP → FFT → frequency-domain equalization → extract data subcarriers → S/P
    % Trim to exact frame length (discards the conv tail from selective channel)
    txLength = cfg.N_OFDMsymbols * (cfg.N_Subcarriers + cfg.CP_length_samples);
    rxSignal = rxSignal(1:txLength);

    % Reshape into [N_sub+CP x N_OFDM] then remove CP rows
    rxParallel = reshape(rxSignal, cfg.N_Subcarriers + cfg.CP_length_samples, cfg.N_OFDMsymbols);
    rxNoCP     = rxParallel(cfg.CP_length_samples+1:end, :);

    % FFT column-wise: time → frequency domain
    outFFT = fft(rxNoCP, cfg.N_Subcarriers, 1);

    % Frequency-domain equalization (ZF / one-tap per subcarrier):
    if cfg.channel_type == "flat"
        % Same scalar h for all subcarriers
        outFFT = outFFT ./ channel;
    else
        % H[k] = FFT of the CIR: each subcarrier divided by its own complex gain
        H      = fft(channel, cfg.N_Subcarriers).';  % [N_sub x 1]
        outFFT = outFFT ./ repmat(H, 1, cfg.N_OFDMsymbols);
    end

    % Extract data subcarriers (discard guard zeros)
    rxData    = outFFT(cfg.GuardSide+1:cfg.GuardSide+cfg.N_DataSubcarriers, :);
    rxSymbols = reshape(rxData, [], 1);
end


function N0 = compute_noise_psd(EbNo_dB, cfg)
% Computes noise PSD N0 = Eb / (Eb/N0), accounting for IFFT energy scaling and code rate.
%
% With UnitAveragePower=true: Es = 1 → Eb = 1/BitsPerSymbol (single carrier).
% OFDM IFFT divides energy by N_Subcarriers → Eb = 1/(BitsPerSymbol × N_sub).
% Coding at rate r means each info bit is spread over 1/r coded bits → Eb scaled up by 1/r:
%   Eb = 1 / (BitsPerSymbol × N_sub × code_rate)
    EbNo_linear = 10^(EbNo_dB/10);

    if cfg.is_ofdm
        EnergyPerBit = (1 / cfg.BitsPerSymbol) * (1 / cfg.N_Subcarriers);
        if cfg.is_coded
            EnergyPerBit = EnergyPerBit / cfg.code_rate;
        end
    else
        EnergyPerBit = 1 / cfg.BitsPerSymbol;
    end

    N0 = EnergyPerBit / EbNo_linear;
end