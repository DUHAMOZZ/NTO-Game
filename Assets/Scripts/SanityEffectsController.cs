using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

public class SanityEffectsController : MonoBehaviour
{
    [Header("Контроллер смены")]
    [SerializeField] private GameShiftController _shiftController;

    [Header("URP Post-Processing (Global Volume)")]
    [SerializeField] private Volume _globalVolume;
    [SerializeField] private float _minVignette = 0.18f;
    [SerializeField] private float _maxVignette = 0.60f;
    [SerializeField] private float _minFilmGrain = 0.08f;
    [SerializeField] private float _maxFilmGrain = 0.88f;
    [SerializeField] private float _minChromaticAberration = 0.0f;
    [SerializeField] private float _maxChromaticAberration = 0.75f;
    [SerializeField] private float _effectSmoothSpeed = 3.5f;

    [Header("Источники света комнаты (Мерцание вразнобой)")]
    [Tooltip("Первый источник света (Point Light 1)")]
    [SerializeField] private Light _deskLampLight;

    [Tooltip("Второй источник света (Point Light 1 (1))")]
    [SerializeField] private Light _secondPointLight;

    [Tooltip("Любые дополнительные источники света")]
    [SerializeField] private Light[] _extraLights;

    [SerializeField] private float _flickerConditionThreshold = 45f;
    [SerializeField] private float _minPauseBetweenFlickers = 1.0f;
    [SerializeField] private float _maxPauseBetweenFlickers = 4.5f;

    [Header("Аудио-эффекты рассудка")]
    [SerializeField] private AudioSource _heartbeatAudio;
    [SerializeField] private float _heartbeatStartThreshold = 75f;
    [SerializeField] private float _heartbeatMaxVolume = 0.80f;

    [SerializeField] private AudioSource _whisperAudio;
    [SerializeField] private float _whisperStartThreshold = 55f;
    [SerializeField] private float _whisperMaxVolume = 0.65f;

    private Vignette _vignette;
    private FilmGrain _filmGrain;
    private ChromaticAberration _chromaticAberration;

    private float _targetConditionPercent = 80f;
    private float _smoothedConditionPercent = 80f;

    // Независимый канал управления для каждого отдельного светильника
    private class LightChannel
    {
        public Light LightComponent;
        public float BaseIntensity;
        public bool IsFlickerBurst;
        public float NextFlickerEventTime;
        public float NextFlickerStepTime;

        public void ScheduleNextBurst(float minPause, float maxPause, float severity, bool initial = false)
        {
            IsFlickerBurst = false;
            float pause = Mathf.Lerp(maxPause, minPause, severity);
            // Случайный разброс времени, чтобы лампы никогда не синхронизировались
            float delay = initial ? Random.Range(0.2f, pause) : Random.Range(pause * 0.45f, pause * 1.55f);
            NextFlickerEventTime = Time.time + delay;
        }
    }

    private readonly List<LightChannel> _channels = new List<LightChannel>();

    private void Awake()
    {
        InitializeLights();
        SetupVolumeOverrides();
    }

    private void InitializeLights()
    {
        _channels.Clear();

        RegisterLight(_deskLampLight);
        RegisterLight(_secondPointLight);

        if (_extraLights != null)
        {
            for (int i = 0; i < _extraLights.Length; i++)
            {
                RegisterLight(_extraLights[i]);
            }
        }
    }

    private void RegisterLight(Light l)
    {
        if (l != null && !_channels.Exists(x => x.LightComponent == l))
        {
            var ch = new LightChannel
            {
                LightComponent = l,
                BaseIntensity = l.intensity
            };
            // Стартовый разброс таймеров
            ch.ScheduleNextBurst(_minPauseBetweenFlickers, _maxPauseBetweenFlickers, 0f, initial: true);
            _channels.Add(ch);
        }
    }

    private void OnEnable()
    {
        if (_shiftController != null)
        {
            _shiftController.OnEffectiveConditionChanged += SetSanityPercent;
            _targetConditionPercent = _shiftController.CurrentEffectiveConditionPercent;
            _smoothedConditionPercent = _targetConditionPercent;
        }
    }

    private void OnDisable()
    {
        if (_shiftController != null)
        {
            _shiftController.OnEffectiveConditionChanged -= SetSanityPercent;
        }
    }

    private void Start()
    {
        if (_shiftController != null)
        {
            _targetConditionPercent = _shiftController.CurrentEffectiveConditionPercent;
            _smoothedConditionPercent = _targetConditionPercent;
        }

        if (_heartbeatAudio != null && !_heartbeatAudio.isPlaying)
        {
            _heartbeatAudio.loop = true;
            _heartbeatAudio.Play();
        }

        if (_whisperAudio != null)
        {
            _whisperAudio.loop = true;
            if (!_whisperAudio.isPlaying)
            {
                _whisperAudio.volume = 0f;
                _whisperAudio.Play();
            }
        }

        ApplyPostProcessing(_smoothedConditionPercent);
        ApplyAudio(_smoothedConditionPercent);
    }

    public void SetSanityPercent(float conditionPercent)
    {
        _targetConditionPercent = Mathf.Clamp(conditionPercent, 0f, 100f);
    }

    private void Update()
    {
        _smoothedConditionPercent = Mathf.Lerp(_smoothedConditionPercent, _targetConditionPercent, Time.deltaTime * _effectSmoothSpeed);

        ApplyPostProcessing(_smoothedConditionPercent);
        UpdateLightsAsynchronously(_smoothedConditionPercent);
        ApplyAudio(_smoothedConditionPercent);
    }

    private void SetupVolumeOverrides()
    {
        if (_globalVolume == null || _globalVolume.profile == null) return;

        if (!_globalVolume.profile.TryGet(out _vignette))
        {
            _vignette = _globalVolume.profile.Add<Vignette>(false);
        }
        if (_vignette != null) _vignette.intensity.overrideState = true;

        if (!_globalVolume.profile.TryGet(out _filmGrain))
        {
            _filmGrain = _globalVolume.profile.Add<FilmGrain>(false);
        }
        if (_filmGrain != null) _filmGrain.intensity.overrideState = true;

        if (!_globalVolume.profile.TryGet(out _chromaticAberration))
        {
            _chromaticAberration = _globalVolume.profile.Add<ChromaticAberration>(false);
        }
        if (_chromaticAberration != null) _chromaticAberration.intensity.overrideState = true;
    }

    private void ApplyPostProcessing(float conditionPercent)
    {
        float stress = 1f - Mathf.Clamp01(conditionPercent / 100f);

        if (_vignette != null)
        {
            _vignette.intensity.value = Mathf.Lerp(_minVignette, _maxVignette, stress);
        }

        if (_filmGrain != null)
        {
            _filmGrain.intensity.value = Mathf.Lerp(_minFilmGrain, _maxFilmGrain, stress);
        }

        if (_chromaticAberration != null)
        {
            _chromaticAberration.intensity.value = Mathf.Lerp(_minChromaticAberration, _maxChromaticAberration, Mathf.Pow(stress, 1.3f));
        }
    }

    private void UpdateLightsAsynchronously(float conditionPercent)
    {
        if (_channels.Count == 0) return;

        bool isNormal = conditionPercent >= _flickerConditionThreshold;
        float now = Time.time;
        float severity = isNormal ? 0f : Mathf.InverseLerp(_flickerConditionThreshold, 0f, conditionPercent);

        for (int i = 0; i < _channels.Count; i++)
        {
            LightChannel ch = _channels[i];
            if (ch.LightComponent == null) continue;

            // Если состояние спокойное — плавно держим/возвращаем стандартную яркость
            if (isNormal)
            {
                ch.IsFlickerBurst = false;
                if (!Mathf.Approximately(ch.LightComponent.intensity, ch.BaseIntensity))
                {
                    ch.LightComponent.intensity = Mathf.MoveTowards(ch.LightComponent.intensity, ch.BaseIntensity, Time.deltaTime * 20f);
                }
                continue;
            }

            // Индивидуальный автомат состояний для этой конкретной лампы
            if (!ch.IsFlickerBurst)
            {
                if (now >= ch.NextFlickerEventTime)
                {
                    // Начинаем мерцание только для ЭТОЙ лампы
                    ch.IsFlickerBurst = true;
                    float burstDuration = Random.Range(0.18f, 0.45f + 0.40f * severity);
                    ch.NextFlickerEventTime = now + burstDuration;
                    ch.NextFlickerStepTime = now;
                }
                else
                {
                    // Пока лампа не мерцает — плавно держит свой базовый свет
                    if (!Mathf.Approximately(ch.LightComponent.intensity, ch.BaseIntensity))
                    {
                        ch.LightComponent.intensity = Mathf.MoveTowards(ch.LightComponent.intensity, ch.BaseIntensity, Time.deltaTime * 15f);
                    }
                }
            }
            else
            {
                // Завершение мерцания для этой лампы
                if (now >= ch.NextFlickerEventTime)
                {
                    ch.IsFlickerBurst = false;
                    ch.LightComponent.intensity = ch.BaseIntensity;
                    ch.ScheduleNextBurst(_minPauseBetweenFlickers, _maxPauseBetweenFlickers, severity);
                }
                // Шаг внутри серии мерцания
                else if (now >= ch.NextFlickerStepTime)
                {
                    float minFactor = Mathf.Lerp(0.35f, 0.0f, severity);

                    // При сильном стрессе лампа может на доли секунды гаснуть в абсолютный 0
                    float flickerFactor = (Random.value < 0.35f * severity)
                        ? 0f
                        : Random.Range(minFactor, 0.88f);

                    ch.LightComponent.intensity = ch.BaseIntensity * flickerFactor;
                    ch.NextFlickerStepTime = now + Random.Range(0.035f, 0.095f);
                }
            }
        }
    }

    private void ApplyAudio(float conditionPercent)
    {
        if (_heartbeatAudio != null)
        {
            float t = Mathf.InverseLerp(_heartbeatStartThreshold, 0f, conditionPercent);
            _heartbeatAudio.volume = t * _heartbeatMaxVolume;
            _heartbeatAudio.pitch = Mathf.Lerp(0.95f, 1.55f, t);
        }

        if (_whisperAudio != null)
        {
            float t = Mathf.InverseLerp(_whisperStartThreshold, 0f, conditionPercent);
            _whisperAudio.volume = t * _whisperMaxVolume;
        }
    }
}