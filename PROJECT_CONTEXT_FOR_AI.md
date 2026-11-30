# ПОЛНЫЙ КОНТЕКСТ ПРОЕКТА ДЛЯ НЕЙРОСЕТИ (DeltaTime Studio)
Дата формирования: 30.11.2026 23:08:42
Версия Unity: 6000.3.28f1
Активная сцена: 0
======================================================================

## 1. ИСХОДНЫЙ КОД C# СКРИПТОВ (Assets/Scripts)
Ниже представлены все пользовательские скрипты игровой логики:

### Файл: `BuildingTarget.cs` (Assets/Scripts/BuildingTarget.cs)
```csharp
using UnityEngine;
using UnityEngine.UI;

public class BuildingTarget : MonoBehaviour
{
    [Header("������ ������")]
    [SerializeField] private string _buildingId = "Building_01";
    public string buildingName = "����������� �����";
    public string sectorCode = "������ �-3";

    [Header("���������� ���������")]
    [SerializeField] private GameObject _outlineObject;
    [SerializeField] private Button _button;

    private RightMonitorMapController _controller;

    public string BuildingId => string.IsNullOrEmpty(_buildingId) ? gameObject.name : _buildingId;

    public void Initialize(RightMonitorMapController controller)
    {
        _controller = controller;

        if (_button != null)
        {
            _button.onClick.RemoveListener(OnClick);
            _button.onClick.AddListener(OnClick);
        }

        SetSelected(false);
    }

    private void OnClick()
    {
        if (_controller != null)
        {
            _controller.SelectBuilding(this);
        }
    }

    public void SetSelected(bool isSelected)
    {
        if (_outlineObject != null)
        {
            _outlineObject.SetActive(isSelected);
        }
    }
}
```

### Файл: `CameraPoint.cs` (Assets/Scripts/CameraPoint.cs)
```csharp
using UnityEngine;
using UnityEngine.UI;

public class CameraPoint : MonoBehaviour
{
    [Header("������ ������")]
    [SerializeField] private string _cameraId = "Camera_01";
    public string cameraName = "������ �1";
    [Tooltip("������� ������, ������� ������ ���������� ��� ���������� �������� �����")]
    public Sprite snapshotSprite;

    [Header("�������� ������")]
    [Tooltip("�����/�������, ������� ���������� ��� ������")]
    [SerializeField] private GameObject _outlineObject;
    [SerializeField] private Button _button;

    private RightMonitorMapController _controller;

    public string CameraId => string.IsNullOrEmpty(_cameraId) ? gameObject.name : _cameraId;

    public void Initialize(RightMonitorMapController controller)
    {
        _controller = controller;

        if (_button != null)
        {
            _button.onClick.RemoveListener(OnClick);
            _button.onClick.AddListener(OnClick);
        }

        SetSelected(false);
    }

    private void OnClick()
    {
        if (_controller != null)
        {
            _controller.SelectCamera(this);
        }
    }

    public void SetSelected(bool isSelected)
    {
        if (_outlineObject != null)
        {
            _outlineObject.SetActive(isSelected);
        }
    }
}
```

### Файл: `GameShiftController.cs` (Assets/Scripts/GameShiftController.cs)
```csharp
using System;
using AnomalyDispatch.Dialogue;
using TMPro;
using UnityEngine;
using UnityEngine.SceneManagement;
using UnityEngine.UI;

public class GameShiftController : MonoBehaviour
{
    private enum ShiftPhase
    {
        Idle,
        WaitingInitialCall,
        InDialogue,
        WaitingRecall,
        ActionPhase,
        BetweenScenarios,
        BankruptPanic,
        ShiftCompleted
    }

    [Header("������������ �����")]
    [SerializeField] private ShiftConfig _shiftConfig;

    [Header("����������� �����")]
    [SerializeField] private LeftMonitorShopController _leftMonitor;
    [SerializeField] private RightMonitorMapController _rightMonitor;
    [SerializeField] private DialogueUI _dialogueUI;

    [Header("UI, ���������� �� ����� ������ (������ �������� + PulseMonitorHUD)")]
    [SerializeField] private GameObject[] _hideDuringDialogue;

    [Header("����� ���������� / ����-���� (����������� �� Canvas)")]
    [SerializeField] private GameObject _endScreenPanel;
    [SerializeField] private TextMeshProUGUI _endTitleText;
    [SerializeField] private TextMeshProUGUI _endSummaryText;
    [SerializeField] private Button _restartButton;
    [SerializeField] private float _panicBeforeGameOverSeconds = 3.5f;

    public event Action<float> OnSanityChanged;
    public event Action<float> OnEffectiveConditionChanged;

    public float CurrentSanityPercent
    {
        get
        {
            if (_shiftConfig == null || _shiftConfig.maxSanity <= 0f) return 100f;
            return Mathf.Clamp((_sanity / _shiftConfig.maxSanity) * 100f, 0f, 100f);
        }
    }

    public float CurrentEffectiveConditionPercent => _lastEffectiveCondition;

    private ShiftPhase _phase = ShiftPhase.Idle;
    private int _scenarioIndex;
    private int _currentStep = 1;
    private int _currency;
    private float _sanity;
    private int _resolvedSuccessCount;

    private float _phaseTimer;
    private bool _isScenarioTimerRunning;
    private float _scenarioTimeRemaining;
    private int _lastDisplayedTimerSec = -1;

    private float _shockStressBonus;
    private float _lastEffectiveCondition = 80f;

    private void Awake()
    {
        if (G.ConversationHandler != null)
        {
            G.ConversationHandler.ManagedExternally = true;
        }

        if (_dialogueUI != null && G.DialogueRunner != null)
        {
            G.DialogueRunner.RegisterUI(_dialogueUI);
        }

        if (_shiftConfig != null)
        {
            _sanity = Mathf.Clamp(_shiftConfig.startingSanity, 0f, _shiftConfig.maxSanity);
            _currency = _shiftConfig.startingCurrency;
        }

        if (_endScreenPanel != null)
        {
            _endScreenPanel.SetActive(false);
        }

        if (_restartButton != null)
        {
            _restartButton.onClick.RemoveListener(RestartShift);
            _restartButton.onClick.AddListener(RestartShift);
        }
    }

    private void OnEnable()
    {
        if (G.DialogueRunner != null)
        {
            G.DialogueRunner.OnConversationEnded += HandleConversationEnded;
        }
    }

    private void OnDisable()
    {
        if (G.DialogueRunner != null)
        {
            G.DialogueRunner.OnConversationEnded -= HandleConversationEnded;
        }
    }

    private void Start()
    {
        if (_shiftConfig == null || _shiftConfig.scenarios == null || _shiftConfig.scenarios.Count == 0)
        {
            Debug.LogError("[GameShiftController] ShiftConfig �� �������� ��� �� �������� ���������!");
            return;
        }

        if (G.PlayerState != null)
        {
            G.PlayerState.ResetAll();
        }

        _currency = _shiftConfig.startingCurrency;
        _sanity = Mathf.Clamp(_shiftConfig.startingSanity, 0f, _shiftConfig.maxSanity);
        _scenarioIndex = 0;
        _resolvedSuccessCount = 0;
        _shockStressBonus = 0f;

        SyncPlayerState();
        OnSanityChanged?.Invoke(CurrentSanityPercent);
        RefreshEffectiveCondition(true);

        if (_leftMonitor != null)
        {
            _leftMonitor.InitializeState(_currency);
            _leftMonitor.SetDispatchEnabled(false);
            _leftMonitor.SetReportText("����� ��������. �������� ����������� ������...");
        }

        if (_shiftConfig.delayBeforeFirstCall <= 0f)
        {
            StartScenario(_scenarioIndex);
        }
        else
        {
            SetDialogueHiddenObjectsVisible(true);
            _phase = ShiftPhase.WaitingInitialCall;
            _phaseTimer = _shiftConfig.delayBeforeFirstCall;
        }
    }

    private void Update()
    {
        if (_shockStressBonus > 0f)
        {
            _shockStressBonus = Mathf.MoveTowards(_shockStressBonus, 0f, Time.deltaTime * 3.5f);
        }

        switch (_phase)
        {
            case ShiftPhase.WaitingInitialCall:
                _phaseTimer -= Time.deltaTime;
                if (_phaseTimer <= 0f)
                {
                    StartScenario(_scenarioIndex);
                }
                break;

            case ShiftPhase.WaitingRecall:
                _phaseTimer -= Time.deltaTime;
                if (_phaseTimer <= 0f)
                {
                    StartCurrentDialogue();
                }
                break;

            case ShiftPhase.ActionPhase:
                if (_isScenarioTimerRunning)
                {
                    _scenarioTimeRemaining -= Time.deltaTime;
                    if (_scenarioTimeRemaining <= 0f)
                    {
                        _scenarioTimeRemaining = 0f;
                        _isScenarioTimerRunning = false;
                        UpdateTimerUI(0);
                        HandleScenarioTimeout();
                    }
                    else
                    {
                        int ceilSec = Mathf.CeilToInt(_scenarioTimeRemaining);
                        if (ceilSec != _lastDisplayedTimerSec)
                        {
                            UpdateTimerUI(ceilSec);
                        }
                    }
                }
                break;

            case ShiftPhase.BetweenScenarios:
                _phaseTimer -= Time.deltaTime;
                if (_phaseTimer <= 0f)
                {
                    int nextIndex = _scenarioIndex + 1;
                    if (nextIndex < _shiftConfig.scenarios.Count)
                    {
                        StartScenario(nextIndex);
                    }
                    else
                    {
                        FinishShift();
                    }
                }
                break;

            case ShiftPhase.BankruptPanic:
                _phaseTimer -= Time.deltaTime;
                if (_phaseTimer <= 0f)
                {
                    ShowBankruptGameOver();
                }
                break;
        }

        RefreshEffectiveCondition(false);
    }

    private ScenarioConfig CurrentScenario
    {
        get
        {
            if (_shiftConfig == null || _shiftConfig.scenarios == null) return null;
            if (_scenarioIndex < 0 || _scenarioIndex >= _shiftConfig.scenarios.Count) return null;
            return _shiftConfig.scenarios[_scenarioIndex];
        }
    }

    private void StartScenario(int index)
    {
        _scenarioIndex = index;
        _currentStep = 1;
        _isScenarioTimerRunning = false;
        _lastDisplayedTimerSec = -1;

        ScenarioConfig scenario = CurrentScenario;
        if (scenario == null)
        {
            FinishShift();
            return;
        }

        if (_rightMonitor != null)
        {
            _rightMonitor.ClearForNewScenario();
            _rightMonitor.SetScenarioClue(scenario);
        }

        if (_leftMonitor != null)
        {
            _leftMonitor.SetDispatchEnabled(false);
            _leftMonitor.UpdateTimerDisplay(-1);
            _leftMonitor.SetReportText($"�������� �����: {scenario.scenarioTitle}");
        }

        StartCurrentDialogue();
    }

    private void StartCurrentDialogue()
    {
        ScenarioConfig scenario = CurrentScenario;
        if (scenario == null || scenario.dialogue == null || G.DialogueRunner == null)
        {
            EnterActionPhase();
            return;
        }

        _phase = ShiftPhase.InDialogue;
        SetDialogueHiddenObjectsVisible(false);
        G.DialogueRunner.StartConversation(scenario.dialogue);
    }

    private void HandleConversationEnded(DialogueNode lastNode)
    {
        if (_phase != ShiftPhase.InDialogue) return;

        SetDialogueHiddenObjectsVisible(true);

        ScenarioConfig scenario = CurrentScenario;
        if (scenario != null &&
            !string.IsNullOrEmpty(scenario.ignoreEndingId) &&
            lastNode != null &&
            string.Equals(lastNode.endingId, scenario.ignoreEndingId, StringComparison.Ordinal))
        {
            ModifySanity(scenario.ignoreSanityDelta);
            if (_leftMonitor != null)
            {
                _leftMonitor.SetReportText("�� �������� ������. �������� +1. ����� ��������� ������� ������ �����...");
            }

            _phase = ShiftPhase.WaitingRecall;
            _phaseTimer = Mathf.Max(0.5f, scenario.recallDelaySeconds);
            return;
        }

        EnterActionPhase();
    }

    private void EnterActionPhase()
    {
        ScenarioConfig scenario = CurrentScenario;
        if (scenario == null) return;

        _phase = ShiftPhase.ActionPhase;
        SetDialogueHiddenObjectsVisible(true);

        if (_leftMonitor != null)
        {
            _leftMonitor.SetDispatchEnabled(true);
            _leftMonitor.SetReportText(string.IsNullOrEmpty(scenario.callerNotesSummary)
                ? "������� ������ �� ������ �������� � ��������� ���������� �����."
                : scenario.callerNotesSummary);
        }

        if (scenario.timeLimitSeconds > 0f)
        {
            _scenarioTimeRemaining = scenario.timeLimitSeconds;
            _isScenarioTimerRunning = true;
            UpdateTimerUI(Mathf.CeilToInt(_scenarioTimeRemaining));
        }
        else
        {
            _isScenarioTimerRunning = false;
            UpdateTimerUI(-1);
        }

        RefreshEffectiveCondition(true);
    }

    public void HandleDispatchRequest(SquadConfig squad, BuildingTarget target)
    {
        if (_phase != ShiftPhase.ActionPhase || squad == null || target == null) return;
        if (_currency < squad.cost) return;

        ScenarioConfig scenario = CurrentScenario;
        if (scenario == null) return;

        ModifyCurrency(-squad.cost);

        bool isLastScenario = (_scenarioIndex >= _shiftConfig.scenarios.Count - 1);

        bool isCorrectBuilding = string.Equals(target.BuildingId, scenario.targetBuildingId, StringComparison.OrdinalIgnoreCase);
        if (!isCorrectBuilding)
        {
            ModifySanity(scenario.wrongBuildingSanityDelta);
            AddShockSpike(25f);

            if (_currency <= 0)
            {
                TriggerBankruptPanic(scenario.wrongBuildingReport);
                return;
            }

            if (_leftMonitor != null)
            {
                _leftMonitor.SetReportText(scenario.wrongBuildingReport);
            }

            if (scenario.wrongBuildingEndsScenario)
            {
                EndCurrentScenario();
            }
            return;
        }

        SquadDispatchRule rule = scenario.FindRule(_currentStep, squad);
        if (rule == null)
        {
            if (_currency <= 0)
            {
                TriggerBankruptPanic($"����� {squad.squadName} ��������� �� ������, ���������� ���.");
                return;
            }

            if (_leftMonitor != null)
            {
                _leftMonitor.SetReportText($"����� {squad.squadName} ��������� �� ������, ���������� ���.");
            }
            EndCurrentScenario();
            return;
        }

        if (rule.rewardCurrency != 0) ModifyCurrency(rule.rewardCurrency);
        if (rule.sanityDelta != 0) ModifySanity(rule.sanityDelta);
        if (rule.sanityDelta < 0) AddShockSpike(Mathf.Clamp(-rule.sanityDelta * 4f, 15f, 40f));

        if (_leftMonitor != null && !string.IsNullOrEmpty(rule.radioReport))
        {
            _leftMonitor.SetReportText($"[�����]: {rule.radioReport}");
        }

        switch (rule.actionType)
        {
            case DispatchActionType.SuccessEndScenario:
                _resolvedSuccessCount++;
                if (_currency <= 0 && !isLastScenario)
                {
                    TriggerBankruptPanic(rule.radioReport);
                    return;
                }
                EndCurrentScenario();
                break;

            case DispatchActionType.AdvanceToStep2:
                _currentStep = 2;
                if (_currency <= 0)
                {
                    ModifySanity(scenario.timeoutSanityDelta);
                    TriggerBankruptPanic($"{rule.radioReport} �� �������� �������� �� ������ �����!");
                }
                break;

            case DispatchActionType.FailEndScenario:
                if (_currency <= 0)
                {
                    TriggerBankruptPanic(rule.radioReport);
                    return;
                }
                EndCurrentScenario();
                break;

            case DispatchActionType.NonTerminalMistake:
                if (_currency <= 0)
                {
                    ModifySanity(scenario.timeoutSanityDelta);
                    TriggerBankruptPanic(rule.radioReport);
                }
                break;
        }
    }

    private void HandleScenarioTimeout()
    {
        ScenarioConfig scenario = CurrentScenario;
        if (scenario == null) return;

        ModifySanity(scenario.timeoutSanityDelta);
        AddShockSpike(35f);

        string report = (_currentStep == 2 && !string.IsNullOrEmpty(scenario.step2TimeoutReport))
            ? scenario.step2TimeoutReport
            : scenario.timeoutReport;

        if (_currency <= 0)
        {
            TriggerBankruptPanic(report);
            return;
        }

        if (_leftMonitor != null)
        {
            _leftMonitor.SetReportText($"[�����]: {report}");
        }

        EndCurrentScenario();
    }

    private void TriggerBankruptPanic(string lastReport)
    {
        _isScenarioTimerRunning = false;
        UpdateTimerUI(-1);
        SetDialogueHiddenObjectsVisible(true);

        if (_leftMonitor != null)
        {
            _leftMonitor.SetDispatchEnabled(false);
            _leftMonitor.SetReportText(
                $"[�����]: {lastReport}\n\n" +
                "�������� ������ ���. ������ ����������. �������� � �������������...");
        }

        _phase = ShiftPhase.BankruptPanic;
        _phaseTimer = _panicBeforeGameOverSeconds;
        RefreshEffectiveCondition(true);
    }

    private void ShowBankruptGameOver()
    {
        _phase = ShiftPhase.ShiftCompleted;
        _isScenarioTimerRunning = false;
        UpdateTimerUI(-1);
        SetDialogueHiddenObjectsVisible(true);

        if (_leftMonitor != null)
        {
            _leftMonitor.SetDispatchEnabled(false);
        }

        string title = "������������� � ����� ���������";
        string summary =
            $"������ �������� ��������� ���������.\n" +
            $"���������� ������ ������ �� �� ���.\n\n" +
            $"������� ������ �������: {_resolvedSuccessCount} �� {_shiftConfig.scenarios.Count}\n" +
            $"��������: {Mathf.RoundToInt(_sanity)}/{Mathf.RoundToInt(_shiftConfig.maxSanity)}";

        ShowEndScreen(title, summary);
    }

    private void EndCurrentScenario()
    {
        _isScenarioTimerRunning = false;
        UpdateTimerUI(-1);

        if (_leftMonitor != null)
        {
            _leftMonitor.SetDispatchEnabled(false);
        }

        _phase = ShiftPhase.BetweenScenarios;
        _phaseTimer = _shiftConfig.delayBetweenScenarios;
        RefreshEffectiveCondition(true);
    }

    private void FinishShift()
    {
        _phase = ShiftPhase.ShiftCompleted;
        _isScenarioTimerRunning = false;
        UpdateTimerUI(-1);
        SetDialogueHiddenObjectsVisible(true);

        if (_leftMonitor != null)
        {
            _leftMonitor.SetDispatchEnabled(false);
        }

        string grade = _resolvedSuccessCount == _shiftConfig.scenarios.Count
            ? "��������� �����"
            : (_resolvedSuccessCount >= 2 ? "����� ���������" : "��ƨ��� ����");

        string summary =
            $"������ �������: {_resolvedSuccessCount} �� {_shiftConfig.scenarios.Count}\n" +
            $"������� ��������: {_currency}\n" +
            $"�������� ��������: {Mathf.RoundToInt(_sanity)}/{Mathf.RoundToInt(_shiftConfig.maxSanity)}";

        ShowEndScreen(grade, summary);
    }

    private void ShowEndScreen(string title, string summary)
    {
        if (_leftMonitor != null)
        {
            _leftMonitor.SetReportText($"{title}\n{summary}");
        }

        if (_endScreenPanel != null)
        {
            _endScreenPanel.SetActive(true);
            if (_endTitleText != null) _endTitleText.text = title;
            if (_endSummaryText != null) _endSummaryText.text = summary;
        }
    }

    public void RestartShift()
    {
        if (G.DialogueRunner != null && G.DialogueRunner.IsRunning)
        {
            G.DialogueRunner.AbortConversation();
        }
        if (G.PlayerState != null)
        {
            G.PlayerState.ResetAll();
        }
        SceneManager.LoadScene(SceneManager.GetActiveScene().buildIndex);
    }

    private void SetDialogueHiddenObjectsVisible(bool isVisible)
    {
        if (_hideDuringDialogue == null) return;
        for (int i = 0; i < _hideDuringDialogue.Length; i++)
        {
            if (_hideDuringDialogue[i] != null && _hideDuringDialogue[i].activeSelf != isVisible)
            {
                _hideDuringDialogue[i].SetActive(isVisible);
            }
        }
    }

    private void ModifyCurrency(int delta)
    {
        _currency = Mathf.Max(0, _currency + delta);
        SyncPlayerState();
        if (_leftMonitor != null)
        {
            _leftMonitor.UpdateCurrencyDisplay(_currency);
        }
    }

    private void ModifySanity(int delta)
    {
        _sanity = Mathf.Clamp(_sanity + delta, 0f, _shiftConfig.maxSanity);
        SyncPlayerState();
        OnSanityChanged?.Invoke(CurrentSanityPercent);
        RefreshEffectiveCondition(true);
    }

    private void AddShockSpike(float amount)
    {
        _shockStressBonus = Mathf.Clamp(_shockStressBonus + amount, 0f, 55f);
        RefreshEffectiveCondition(true);
    }

    private void RefreshEffectiveCondition(bool forceNotify)
    {
        float effective = CalculateEffectiveConditionPercent();
        if (forceNotify || Mathf.Abs(effective - _lastEffectiveCondition) >= 0.25f)
        {
            _lastEffectiveCondition = effective;
            OnEffectiveConditionChanged?.Invoke(_lastEffectiveCondition);
        }
    }

    private float CalculateEffectiveConditionPercent()
    {
        if (_phase == ShiftPhase.BankruptPanic || (_currency <= 0 && _phase != ShiftPhase.ShiftCompleted))
        {
            return 0f;
        }

        if (_phase == ShiftPhase.ShiftCompleted && _currency <= 0 && _resolvedSuccessCount < _shiftConfig.scenarios.Count)
        {
            return 0f;
        }

        float stress = 100f - CurrentSanityPercent;

        if (_phase != ShiftPhase.ShiftCompleted)
        {
            if (_currency == 3) stress += 10f;
            else if (_currency == 2) stress += 24f;
            else if (_currency == 1) stress += 42f;
        }

        if (_phase == ShiftPhase.ActionPhase && _isScenarioTimerRunning && _scenarioTimeRemaining < 45f)
        {
            float urgency = 1f - Mathf.Clamp01(_scenarioTimeRemaining / 45f);
            stress += urgency * 36f;
        }

        stress += _shockStressBonus;

        return Mathf.Clamp(100f - stress, 0f, 100f);
    }

    private void UpdateTimerUI(int wholeSeconds)
    {
        _lastDisplayedTimerSec = wholeSeconds;
        if (_leftMonitor != null)
        {
            _leftMonitor.UpdateTimerDisplay(wholeSeconds);
        }
    }

    private void SyncPlayerState()
    {
        if (G.PlayerState != null)
        {
            G.PlayerState.SetNumber("caps", _currency);
            G.PlayerState.SetNumber("sanity", _sanity);
        }
    }

#if UNITY_EDITOR
    public string DebugStatusSummary =>
        $"����: {_phase} | ��������: {(CurrentScenario != null ? CurrentScenario.scenarioTitle : "���")} | ���: {_currentStep} | ��������: {_currency} | ��������: {_sanity} | ���. ���������: {_lastEffectiveCondition:0}";

    public void DebugJumpToScenario(int index)
    {
        if (_shiftConfig == null || _shiftConfig.scenarios == null) return;
        if (index < 0 || index >= _shiftConfig.scenarios.Count) return;

        if (_endScreenPanel != null) _endScreenPanel.SetActive(false);

        if (G.DialogueRunner != null && G.DialogueRunner.IsRunning)
        {
            G.DialogueRunner.AbortConversation();
        }

        StartScenario(index);
    }

    public void DebugSkipDialogue()
    {
        if (_phase != ShiftPhase.InDialogue) return;

        if (G.DialogueRunner != null && G.DialogueRunner.IsRunning)
        {
            G.DialogueRunner.AbortConversation();
        }

        EnterActionPhase();
    }

    public void DebugAddCurrency(int amount)
    {
        ModifyCurrency(amount);
        RefreshEffectiveCondition(true);
    }

    public void DebugSetSanity(float sanityValue)
    {
        _sanity = Mathf.Clamp(sanityValue, 0f, _shiftConfig.maxSanity);
        SyncPlayerState();
        OnSanityChanged?.Invoke(CurrentSanityPercent);
        RefreshEffectiveCondition(true);
    }

    public void DebugSetTimerRemaining(float seconds)
    {
        if (_phase == ShiftPhase.ActionPhase && _isScenarioTimerRunning)
        {
            _scenarioTimeRemaining = Mathf.Max(0.1f, seconds);
            UpdateTimerUI(Mathf.CeilToInt(_scenarioTimeRemaining));
            RefreshEffectiveCondition(true);
        }
    }
#endif
}
```

### Файл: `LeftMonitorShopController.cs` (Assets/Scripts/LeftMonitorShopController.cs)
```csharp
using System;
using TMPro;
using UnityEngine;
using UnityEngine.UI;

[Serializable]
public class SquadButtonSlot
{
    public SquadConfig config;
    public Button button;
    public TextMeshProUGUI labelText;
    public GameObject selectedHighlight;
}

public class LeftMonitorShopController : MonoBehaviour
{
    [Header("������� ������")]
    [SerializeField] private RightMonitorMapController _rightMapMonitor;
    [SerializeField] private GameShiftController _shiftController;

    [Header("����� ������� (����� 2x2)")]
    [SerializeField] private SquadButtonSlot[] _squadSlots;

    [Header("HUD ������ ��������")]
    [SerializeField] private TextMeshProUGUI _currencyText;
    [SerializeField] private TextMeshProUGUI _timerText;
    [SerializeField] private GameObject _timerContainer;

    [Header("�������� � ����������")]
    [SerializeField] private Button _dispatchButton;
    [SerializeField] private TextMeshProUGUI _dispatchBtnText;
    [SerializeField] private TextMeshProUGUI _reportLogText;

    private SquadConfig _selectedSquad;
    private int _currentCurrency;
    private bool _dispatchAllowed;
    private BuildingTarget _cachedTarget;

    private void Awake()
    {
        SetupSquadButtons();

        if (_dispatchButton != null)
        {
            _dispatchButton.onClick.RemoveListener(OnDispatchClicked);
            _dispatchButton.onClick.AddListener(OnDispatchClicked);
        }

        if (_rightMapMonitor != null)
        {
            _rightMapMonitor.OnBuildingSelected += HandleBuildingSelected;
        }
    }

    private void OnDestroy()
    {
        if (_rightMapMonitor != null)
        {
            _rightMapMonitor.OnBuildingSelected -= HandleBuildingSelected;
        }
    }

    private void SetupSquadButtons()
    {
        if (_squadSlots == null) return;

        for (int i = 0; i < _squadSlots.Length; i++)
        {
            SquadButtonSlot slot = _squadSlots[i];
            if (slot == null || slot.config == null || slot.button == null) continue;

            if (slot.labelText != null)
            {
                slot.labelText.text = $"{slot.config.squadName} [{slot.config.cost}]";
            }

            if (slot.selectedHighlight != null)
            {
                slot.selectedHighlight.SetActive(false);
            }

            SquadConfig capturedCfg = slot.config;
            slot.button.onClick.RemoveAllListeners();
            slot.button.onClick.AddListener(() => SelectSquad(capturedCfg));
        }
    }

    public void InitializeState(int startingCurrency)
    {
        _currentCurrency = startingCurrency;
        UpdateCurrencyDisplay(startingCurrency);
        UpdateTimerDisplay(-1);
        ClearSelectedSquad();
    }

    public void SetDispatchEnabled(bool isEnabled)
    {
        _dispatchAllowed = isEnabled;
        if (!isEnabled)
        {
            ClearSelectedSquad();
        }
        RefreshDispatchButtonState();
    }

    public void UpdateCurrencyDisplay(int newCurrency)
    {
        _currentCurrency = newCurrency;
        if (_currencyText != null)
        {
            _currencyText.text = $"��������: {_currentCurrency}";
        }
        RefreshDispatchButtonState();
    }

    public void UpdateTimerDisplay(int remainingSeconds)
    {
        bool show = remainingSeconds >= 0;
        if (_timerContainer != null)
        {
            _timerContainer.SetActive(show);
        }

        if (_timerText != null)
        {
            _timerText.text = show ? $"�����: {remainingSeconds} �" : string.Empty;
        }
    }

    public void SetReportText(string text)
    {
        if (_reportLogText != null)
        {
            _reportLogText.text = text;
        }
    }

    public void ClearSelectedSquad()
    {
        _selectedSquad = null;
        UpdateSlotHighlights();
        RefreshDispatchButtonState();
    }

    private void HandleBuildingSelected(BuildingTarget target)
    {
        _cachedTarget = target;
        RefreshDispatchButtonState();
    }

    private void SelectSquad(SquadConfig cfg)
    {
        if (!_dispatchAllowed) return;

        _selectedSquad = cfg;
        UpdateSlotHighlights();
        RefreshDispatchButtonState();
    }

    private void UpdateSlotHighlights()
    {
        if (_squadSlots == null) return;

        for (int i = 0; i < _squadSlots.Length; i++)
        {
            SquadButtonSlot slot = _squadSlots[i];
            if (slot != null && slot.selectedHighlight != null)
            {
                slot.selectedHighlight.SetActive(_selectedSquad != null && slot.config == _selectedSquad);
            }
        }
    }

    private void RefreshDispatchButtonState()
    {
        if (_dispatchButton == null || _dispatchBtnText == null) return;

        if (!_dispatchAllowed)
        {
            _dispatchButton.interactable = false;
            _dispatchBtnText.text = "�������� ������";
            return;
        }

        if (_rightMapMonitor != null)
        {
            _cachedTarget = _rightMapMonitor.CurrentBuilding;
        }

        bool hasTarget = _cachedTarget != null;
        bool hasSquad = _selectedSquad != null;
        bool enoughMoney = hasSquad && (_currentCurrency >= _selectedSquad.cost);

        _dispatchButton.interactable = hasTarget && hasSquad && enoughMoney;

        if (!hasSquad)
        {
            _dispatchBtnText.text = "�������� �����";
        }
        else if (!hasTarget)
        {
            _dispatchBtnText.text = "�������� ������ �� �����";
        }
        else if (!enoughMoney)
        {
            _dispatchBtnText.text = $"�� ������� �������� ({_selectedSquad.cost})";
        }
        else
        {
            _dispatchBtnText.text = $"��������� [{_selectedSquad.squadName}]";
        }
    }

    private void OnDispatchClicked()
    {
        if (!_dispatchAllowed || _selectedSquad == null || _rightMapMonitor == null || _rightMapMonitor.CurrentBuilding == null)
        {
            return;
        }

        SquadConfig dispatchedSquad = _selectedSquad;
        BuildingTarget targetBuilding = _rightMapMonitor.CurrentBuilding;
        ClearSelectedSquad();

        if (_shiftController != null)
        {
            _shiftController.HandleDispatchRequest(dispatchedSquad, targetBuilding);
        }
    }
}
```

### Файл: `RightMonitorMapController.cs` (Assets/Scripts/RightMonitorMapController.cs)
```csharp
using System;
using System.Collections;
using TMPro;
using UnityEngine;
using UnityEngine.UI;

public class RightMonitorMapController : MonoBehaviour
{
    [Header("����� ������������� �����")]
    [SerializeField] private CameraPoint[] _cameraPoints;
    [SerializeField] private BuildingTarget[] _buildingTargets;

    [Header("����� �����: ������ ������")]
    [Tooltip("CanvasGroup ������ ������ ��� ���������� �������������")]
    [SerializeField] private CanvasGroup _snapshotBtnCanvasGroup;
    [SerializeField] private Button _takeSnapshotButton;
    [SerializeField] private Image _snapshotDisplayImage;
    [SerializeField] private GameObject _noSignalPlaceholder;
    [SerializeField] private Image _screenFlashImage;
    [SerializeField] private TextMeshProUGUI _snapshotDescriptionText;

    [Header("����������� ������ (�����������)")]
    [SerializeField] private Button _zoomToggleButton;
    [SerializeField] private TextMeshProUGUI _zoomButtonText;
    [SerializeField] private float _zoomedScale = 2f;

    [Header("�������������� ������� (UI TextMeshPro)")]
    [SerializeField] private TextMeshProUGUI _cameraStatusText;
    [SerializeField] private TextMeshProUGUI _targetBuildingText;

    public CameraPoint CurrentCamera { get; private set; }
    public BuildingTarget CurrentBuilding { get; private set; }

    public event Action<BuildingTarget> OnBuildingSelected;
    public event Action<CameraPoint> OnCameraSelected;

    private string _activeClueCameraId;
    private Sprite _activeClueSprite;
    private string _activeClueDescription;
    private float _secondSnapshotDelay;
    private Sprite _secondClueSprite;
    private string _secondClueDescription;

    private float _firstClueSnapTime = -1f;
    private bool _hasSnappedClueOnce;
    private bool _isZoomed;
    private Coroutine _flashCoroutine;

    private void Awake()
    {
        if (_cameraPoints != null)
        {
            for (int i = 0; i < _cameraPoints.Length; i++)
            {
                if (_cameraPoints[i] != null) _cameraPoints[i].Initialize(this);
            }
        }

        if (_buildingTargets != null)
        {
            for (int i = 0; i < _buildingTargets.Length; i++)
            {
                if (_buildingTargets[i] != null) _buildingTargets[i].Initialize(this);
            }
        }

        if (_takeSnapshotButton != null)
        {
            _takeSnapshotButton.onClick.RemoveListener(OnTakeSnapshotClicked);
            _takeSnapshotButton.onClick.AddListener(OnTakeSnapshotClicked);
        }

        if (_zoomToggleButton != null)
        {
            _zoomToggleButton.onClick.RemoveListener(ToggleZoom);
            _zoomToggleButton.onClick.AddListener(ToggleZoom);
        }

        ClearForNewScenario();
    }

    public void SetScenarioClue(ScenarioConfig scenario)
    {
        _firstClueSnapTime = -1f;
        _hasSnappedClueOnce = false;

        if (scenario == null)
        {
            _activeClueCameraId = null;
            _activeClueSprite = null;
            _activeClueDescription = null;
            _secondSnapshotDelay = 0f;
            _secondClueSprite = null;
            _secondClueDescription = null;
            return;
        }

        _activeClueCameraId = scenario.clueCameraId;
        _activeClueSprite = scenario.clueSnapshot;
        _activeClueDescription = scenario.clueDescription;
        _secondSnapshotDelay = scenario.secondSnapshotDelay;
        _secondClueSprite = scenario.secondClueSnapshot;
        _secondClueDescription = scenario.secondClueDescription;
    }

    public void ClearForNewScenario()
    {
        CurrentCamera = null;
        CurrentBuilding = null;
        _firstClueSnapTime = -1f;
        _hasSnappedClueOnce = false;

        if (_cameraPoints != null)
        {
            for (int i = 0; i < _cameraPoints.Length; i++)
            {
                if (_cameraPoints[i] != null) _cameraPoints[i].SetSelected(false);
            }
        }

        if (_buildingTargets != null)
        {
            for (int i = 0; i < _buildingTargets.Length; i++)
            {
                if (_buildingTargets[i] != null) _buildingTargets[i].SetSelected(false);
            }
        }

        SetSnapshotButtonActive(false);
        SetZoomState(false);

        if (_snapshotDisplayImage != null) _snapshotDisplayImage.sprite = null;
        if (_noSignalPlaceholder != null) _noSignalPlaceholder.SetActive(true);
        if (_screenFlashImage != null) _screenFlashImage.gameObject.SetActive(false);
        if (_snapshotDescriptionText != null) _snapshotDescriptionText.text = "�������� ������ �� ����� � �������� ������.";

        UpdateStatusText();
        OnBuildingSelected?.Invoke(null);
    }

    public void SelectCamera(CameraPoint selectedCam)
    {
        CurrentCamera = selectedCam;

        if (_cameraPoints != null)
        {
            for (int i = 0; i < _cameraPoints.Length; i++)
            {
                if (_cameraPoints[i] != null)
                {
                    _cameraPoints[i].SetSelected(_cameraPoints[i] == selectedCam);
                }
            }
        }

        SetSnapshotButtonActive(selectedCam != null);
        UpdateStatusText();
        OnCameraSelected?.Invoke(selectedCam);
    }

    public void SelectBuilding(BuildingTarget selectedBuilding)
    {
        CurrentBuilding = selectedBuilding;

        if (_buildingTargets != null)
        {
            for (int i = 0; i < _buildingTargets.Length; i++)
            {
                if (_buildingTargets[i] != null)
                {
                    _buildingTargets[i].SetSelected(_buildingTargets[i] == selectedBuilding);
                }
            }
        }

        UpdateStatusText();
        OnBuildingSelected?.Invoke(selectedBuilding);
    }

    private void OnTakeSnapshotClicked()
    {
        if (CurrentCamera == null) return;

        bool isClueCamera = !string.IsNullOrEmpty(_activeClueCameraId) &&
                            string.Equals(CurrentCamera.CameraId, _activeClueCameraId, StringComparison.OrdinalIgnoreCase);

        Sprite chosenSprite = CurrentCamera.snapshotSprite;
        string descriptionText = "�� ������� �� ��������. �������������� �������� �� ����������.";

        if (isClueCamera)
        {
            if (_activeClueSprite != null) chosenSprite = _activeClueSprite;
            descriptionText = _activeClueDescription;

            if (_secondSnapshotDelay > 0f && !string.IsNullOrEmpty(_secondClueDescription))
            {
                if (!_hasSnappedClueOnce)
                {
                    _hasSnappedClueOnce = true;
                    _firstClueSnapTime = Time.time;
                }
                else
                {
                    float elapsedSinceFirst = Time.time - _firstClueSnapTime;
                    if (elapsedSinceFirst >= _secondSnapshotDelay)
                    {
                        if (_secondClueSprite != null) chosenSprite = _secondClueSprite;
                        descriptionText = _secondClueDescription;
                    }
                    else
                    {
                        int left = Mathf.CeilToInt(_secondSnapshotDelay - elapsedSinceFirst);
                        descriptionText = $"{_activeClueDescription}\n(��������� ������ ����� {left} ���. ��� �������� ��������)";
                    }
                }
            }
        }

        if (_snapshotDisplayImage != null && chosenSprite != null)
        {
            _snapshotDisplayImage.sprite = chosenSprite;
        }

        if (_snapshotDescriptionText != null)
        {
            _snapshotDescriptionText.text = descriptionText;
        }

        if (_noSignalPlaceholder != null)
        {
            _noSignalPlaceholder.SetActive(false);
        }

        SetZoomState(false);

        if (_screenFlashImage != null)
        {
            if (_flashCoroutine != null) StopCoroutine(_flashCoroutine);
            _flashCoroutine = StartCoroutine(FlashRoutine());
        }
    }

    private void ToggleZoom()
    {
        if (_snapshotDisplayImage == null || _snapshotDisplayImage.sprite == null) return;
        SetZoomState(!_isZoomed);
    }

    private void SetZoomState(bool zoomed)
    {
        _isZoomed = zoomed;
        if (_snapshotDisplayImage != null)
        {
            float scale = zoomed ? _zoomedScale : 1f;
            _snapshotDisplayImage.rectTransform.localScale = new Vector3(scale, scale, 1f);
        }
        if (_zoomButtonText != null)
        {
            _zoomButtonText.text = zoomed ? "�������: 2x" : "�������: 1x";
        }
    }

    private IEnumerator FlashRoutine()
    {
        _screenFlashImage.gameObject.SetActive(true);
        _screenFlashImage.color = new Color(1f, 1f, 1f, 0.75f);

        const float duration = 0.12f;
        float elapsed = 0f;

        while (elapsed < duration)
        {
            elapsed += Time.deltaTime;
            float alpha = Mathf.Lerp(0.75f, 0f, elapsed / duration);
            _screenFlashImage.color = new Color(1f, 1f, 1f, alpha);
            yield return null;
        }

        _screenFlashImage.gameObject.SetActive(false);
        _flashCoroutine = null;
    }

    private void SetSnapshotButtonActive(bool isActive)
    {
        if (_snapshotBtnCanvasGroup != null)
        {
            _snapshotBtnCanvasGroup.alpha = isActive ? 1.0f : 0.25f;
            _snapshotBtnCanvasGroup.interactable = isActive;
            _snapshotBtnCanvasGroup.blocksRaycasts = isActive;
        }
    }

    private void UpdateStatusText()
    {
        if (_cameraStatusText != null)
        {
            _cameraStatusText.text = CurrentCamera != null
                ? $"������: {CurrentCamera.cameraName}"
                : "������: �������� �� �����";
        }

        if (_targetBuildingText != null)
        {
            _targetBuildingText.text = CurrentBuilding != null
                ? $"����: {CurrentBuilding.buildingName} [{CurrentBuilding.sectorCode}]"
                : "���� ��������: �� �������";
        }
    }
}
```

### Файл: `RoomViewController.cs` (Assets/Scripts/RoomViewController.cs)
```csharp
using System.Collections;
using UnityEngine;

public class RoomViewController : MonoBehaviour
{
    [Header("��������� �����")]
    [Tooltip("������ ����� �� ��� Y (��������: 0 - ����, 90 - ������ �������, 180 - ����� �����, -90 - ����� �������)")]
    [SerializeField] private float[] _targetYawAngles = new float[] { -45f, 0f, 45f, 180f };

    [Tooltip("��������� ������ �������")]
    [SerializeField] private int _currentIndex = 1; // �� ��������� ������� � ����� (0 ��������)

    [Header("��������� ���������")]
    [Tooltip("����� �������� � ��������")]
    [SerializeField] private float _rotationDuration = 0.35f;

    [Tooltip("������ ��������� �������� (������ � ���������� ������)")]
    [SerializeField] private AnimationCurve _smoothCurve = AnimationCurve.EaseInOut(0, 0, 1, 1);

    [Tooltip("����������� �� ������� �� ����� �� 360 ��������")]
    [SerializeField] private bool _isCyclic = true;

    private Coroutine _rotationCoroutine;

    private void Start()
    {
        // ������������� ��������� ���� ��� �������� ��� ������ ����
        if (_targetYawAngles != null && _targetYawAngles.Length > 0)
        {
            _currentIndex = Mathf.Clamp(_currentIndex, 0, _targetYawAngles.Length - 1);
            transform.rotation = Quaternion.Euler(0f, _targetYawAngles[_currentIndex], 0f);
        }
    }

    /// <summary>
    /// ������� �� ���� ��� ����� (������ �� ������ UI �����)
    /// </summary>
    public void RotateLeft()
    {
        ChangeViewIndex(-1);
    }

    /// <summary>
    /// ������� �� ���� ��� ������ (������ �� ������ UI ������)
    /// </summary>
    public void RotateRight()
    {
        ChangeViewIndex(1);
    }

    private void ChangeViewIndex(int direction)
    {
        if (_targetYawAngles == null || _targetYawAngles.Length == 0) return;

        int newIndex = _currentIndex + direction;

        if (_isCyclic)
        {
            // ��������� ������� �� ����� (� ���������� �� ������ � ��������)
            if (newIndex >= _targetYawAngles.Length) newIndex = 0;
            else if (newIndex < 0) newIndex = _targetYawAngles.Length - 1;
        }
        else
        {
            // ��������� � ������� ��� ��������� ��������
            newIndex = Mathf.Clamp(newIndex, 0, _targetYawAngles.Length - 1);
            if (newIndex == _currentIndex) return; // ��� �� ����
        }

        _currentIndex = newIndex;
        RotateToAngle(_targetYawAngles[_currentIndex]);
    }

    private void RotateToAngle(float targetAngleY)
    {
        // ���� ��� �������� � ��������� ������� �������, ����� ���������� ����� ����
        if (_rotationCoroutine != null)
        {
            StopCoroutine(_rotationCoroutine);
        }

        _rotationCoroutine = StartCoroutine(SmoothRotateRoutine(targetAngleY));
    }

    private IEnumerator SmoothRotateRoutine(float targetYaw)
    {
        Quaternion startRotation = transform.rotation;
        Quaternion targetRotation = Quaternion.Euler(0f, targetYaw, 0f);

        float elapsed = 0f;

        while (elapsed < _rotationDuration)
        {
            elapsed += Time.deltaTime;
            float progress = Mathf.Clamp01(elapsed / _rotationDuration);
            float curveValue = _smoothCurve.Evaluate(progress);

            // Quaternion.Slerp ��� �������� ���������� ���� �������� �����
            transform.rotation = Quaternion.Slerp(startRotation, targetRotation, curveValue);

            yield return null;
        }

        transform.rotation = targetRotation;
        _rotationCoroutine = null;
    }
}
```

### Файл: `SanityEffectsController.cs` (Assets/Scripts/SanityEffectsController.cs)
```csharp
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

public class SanityEffectsController : MonoBehaviour
{
    [Header("�������� ������")]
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

    [Header("�������� ����� ��� ������� �������")]
    [SerializeField] private Light _deskLampLight;
    [SerializeField] private float _flickerConditionThreshold = 40f;
    [SerializeField] private float _minPauseBetweenFlickers = 1.2f;
    [SerializeField] private float _maxPauseBetweenFlickers = 5.5f;

    [Header("�����-������� (�����������)")]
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
    private float _baseLampIntensity = 1f;

    private bool _isFlickerBurst;
    private float _nextFlickerEventTime;
    private float _nextFlickerStepTime;

    private void Awake()
    {
        if (_deskLampLight != null)
        {
            _baseLampIntensity = _deskLampLight.intensity;
        }

        SetupVolumeOverrides();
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

        ApplyPostProcessing(_smoothedConditionPercent);
        ApplyAudio(_smoothedConditionPercent);
        ScheduleNextFlickerBurst();
    }

    public void SetSanityPercent(float conditionPercent)
    {
        _targetConditionPercent = Mathf.Clamp(conditionPercent, 0f, 100f);
    }

    private void Update()
    {
        _smoothedConditionPercent = Mathf.Lerp(_smoothedConditionPercent, _targetConditionPercent, Time.deltaTime * _effectSmoothSpeed);

        ApplyPostProcessing(_smoothedConditionPercent);
        UpdateLampFlicker(_smoothedConditionPercent);
        ApplyAudio(_smoothedConditionPercent);
    }

    private void SetupVolumeOverrides()
    {
        if (_globalVolume == null || _globalVolume.profile == null) return;

        if (!_globalVolume.profile.TryGet(out _vignette))
        {
            _vignette = _globalVolume.profile.Add<Vignette>(false);
        }
        if (_vignette != null)
        {
            _vignette.intensity.overrideState = true;
        }

        if (!_globalVolume.profile.TryGet(out _filmGrain))
        {
            _filmGrain = _globalVolume.profile.Add<FilmGrain>(false);
        }
        if (_filmGrain != null)
        {
            _filmGrain.intensity.overrideState = true;
        }

        if (!_globalVolume.profile.TryGet(out _chromaticAberration))
        {
            _chromaticAberration = _globalVolume.profile.Add<ChromaticAberration>(false);
        }
        if (_chromaticAberration != null)
        {
            _chromaticAberration.intensity.overrideState = true;
        }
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

    private void UpdateLampFlicker(float conditionPercent)
    {
        if (_deskLampLight == null) return;

        if (conditionPercent >= _flickerConditionThreshold)
        {
            _isFlickerBurst = false;
            if (!Mathf.Approximately(_deskLampLight.intensity, _baseLampIntensity))
            {
                _deskLampLight.intensity = Mathf.MoveTowards(_deskLampLight.intensity, _baseLampIntensity, Time.deltaTime * 20f);
            }
            return;
        }

        float now = Time.time;
        float severity = Mathf.InverseLerp(_flickerConditionThreshold, 0f, conditionPercent);

        if (!_isFlickerBurst)
        {
            if (now >= _nextFlickerEventTime)
            {
                _isFlickerBurst = true;
                float burstDuration = Random.Range(0.20f, 0.55f + 0.35f * severity);
                _nextFlickerEventTime = now + burstDuration;
                _nextFlickerStepTime = now;
            }
        }
        else
        {
            if (now >= _nextFlickerEventTime)
            {
                _isFlickerBurst = false;
                _deskLampLight.intensity = _baseLampIntensity;
                float pause = Mathf.Lerp(_maxPauseBetweenFlickers, _minPauseBetweenFlickers, severity);
                _nextFlickerEventTime = now + Random.Range(pause * 0.6f, pause * 1.2f);
                return;
            }

            if (now >= _nextFlickerStepTime)
            {
                float minFactor = Mathf.Lerp(0.35f, 0.02f, severity);
                _deskLampLight.intensity = _baseLampIntensity * Random.Range(minFactor, 0.90f);
                _nextFlickerStepTime = now + Random.Range(0.035f, 0.085f);
            }
        }
    }

    private void ScheduleNextFlickerBurst()
    {
        _isFlickerBurst = false;
        _nextFlickerEventTime = Time.time + Random.Range(_minPauseBetweenFlickers, _maxPauseBetweenFlickers);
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
```

### Файл: `ScenarioConfig.cs` (Assets/Scripts/ScenarioConfig.cs)
```csharp
using System;
using System.Collections.Generic;
using AnomalyDispatch.Dialogue;
using UnityEngine;

public enum DispatchActionType
{
    SuccessEndScenario,
    AdvanceToStep2,
    FailEndScenario,
    NonTerminalMistake
}

[Serializable]
public class SquadDispatchRule
{
    public SquadConfig squad;
    public DispatchActionType actionType = DispatchActionType.FailEndScenario;
    public int rewardCurrency = 0;
    public int sanityDelta = 0;
    [TextArea(2, 4)] public string radioReport;
}

[CreateAssetMenu(fileName = "Scenario_New", menuName = "DeltaTime/Scenario Config")]
public class ScenarioConfig : ScriptableObject
{
    [Header("������������� � ������")]
    public string scenarioId = "scenario_01";
    public string scenarioTitle = "�������� 1. ����";
    public DialogueConversation dialogue;

    [Tooltip("������� ������ ������, ������� ������� �� ����� �������� ����� ��������� ���������")]
    [TextArea(2, 4)] public string callerNotesSummary;

    [Header("����� �� ������ ��������")]
    [Tooltip("ID ������-���� (������ ��������� � BuildingTarget.BuildingId)")]
    public string targetBuildingId = "Building_01";

    [Tooltip("ID ������, �� ������� ����� ��������/����� (��������� � CameraPoint.CameraId)")]
    public string clueCameraId = "Camera_01";

    [Tooltip("������������ ������ ������ ��� ����� �������� (���� ����� � ������������ ������ ����� ������)")]
    public Sprite clueSnapshot;

    [TextArea(2, 4)] public string clueDescription;

    [Header("��������� ������ (��������, ��� ��� ����� 10 ���)")]
    public float secondSnapshotDelay = 0f;
    public Sprite secondClueSnapshot;
    [TextArea(2, 4)] public string secondClueDescription;

    [Header("������ (0 = ��� ����������� �������)")]
    public float timeLimitSeconds = 0f;
    public int timeoutSanityDelta = -8;
    [TextArea(2, 3)] public string timeoutReport = "����� �����. ������ �� ������.";
    [TextArea(2, 3)] public string step2TimeoutReport = "������ ���� �������, �� �������� ����� �� �����.";

    [Header("������� �������: ��� 1")]
    public List<SquadDispatchRule> step1Rules = new List<SquadDispatchRule>();

    [Header("������� �������: ��� 2 (��� ������������ �������)")]
    public List<SquadDispatchRule> step2Rules = new List<SquadDispatchRule>();

    [Header("������ ������ ������ �� �����")]
    public bool wrongBuildingEndsScenario = true;
    public int wrongBuildingSanityDelta = -2;
    [TextArea(2, 3)] public string wrongBuildingReport = "������ �����������: ����� ������ �� ������� ������!";

    [Header("������������� ������ (�����������, �������� ���)")]
    public string ignoreEndingId = "";
    public int ignoreSanityDelta = 1;
    public float recallDelaySeconds = 2.5f;

    public SquadDispatchRule FindRule(int step, SquadConfig squad)
    {
        if (squad == null) return null;
        List<SquadDispatchRule> list = (step == 2) ? step2Rules : step1Rules;
        if (list == null) return null;

        for (int i = 0; i < list.Count; i++)
        {
            if (list[i] != null && list[i].squad == squad)
            {
                return list[i];
            }
        }
        return null;
    }
}
```

### Файл: `ShiftConfig.cs` (Assets/Scripts/ShiftConfig.cs)
```csharp
using System.Collections.Generic;
using UnityEngine;

[CreateAssetMenu(fileName = "ShiftConfig", menuName = "DeltaTime/Shift Config")]
public class ShiftConfig : ScriptableObject
{
    [Header("��������� ��������� �����")]
    public int startingCurrency = 6;
    [Range(0f, 100f)] public float startingSanity = 50f;
    public float maxSanity = 100f;

    [Header("�������� ���������")]
    public float delayBeforeFirstCall = 0.5f;
    public float delayBetweenScenarios = 4.0f;

    [Header("������� ��������� �����")]
    public List<ScenarioConfig> scenarios = new List<ScenarioConfig>();
}
```

### Файл: `SquadConfig.cs` (Assets/Scripts/SquadConfig.cs)
```csharp
using UnityEngine;

[CreateAssetMenu(fileName = "NewSquad", menuName = "DeltaTime/Squad Config")]
public class SquadConfig : ScriptableObject
{
    public string squadId = "gbr";
    public string squadName = "���";
    public int cost = 1;
    [TextArea] public string description = "������� �����";
}
```

### Файл: `ECGLineGraphic.cs` (Assets/Scripts/UI/ECGLineGraphic.cs)
```csharp
using UnityEngine;
using UnityEngine.UI;

[RequireComponent(typeof(CanvasRenderer))]
public class ECGLineGraphic : MaskableGraphic
{
    [Header("��������� ����� ���")]
    [SerializeField, Range(16, 128)] private int _sampleCount = 72;
    [SerializeField] private float _lineThickness = 3.0f;
    [SerializeField] private float _cyclesVisible = 2.0f;
    [SerializeField, Range(0f, 1f)] private float _tailMinAlpha = 0.15f;

    private float _scrollPhase;
    private float _jitterAmount;
    private float _noiseTimer;

    public void UpdateWave(float scrollPhase, float jitterAmount, Color lineColor)
    {
        _scrollPhase = scrollPhase;
        _jitterAmount = jitterAmount;
        _noiseTimer = Time.time;

        if (color != lineColor)
        {
            color = lineColor;
        }

        SetVerticesDirty();
    }

    protected override void OnPopulateMesh(VertexHelper vh)
    {
        vh.Clear();

        Rect rect = GetPixelAdjustedRect();
        if (rect.width <= 0f || rect.height <= 0f || _sampleCount < 2) return;

        float halfHeight = rect.height * 0.40f;
        float centerY = rect.center.y;
        float halfThickness = _lineThickness * 0.5f;

        Color baseColor = color;
        Vector2 prevPoint = EvaluatePoint(0, rect, centerY, halfHeight);

        for (int i = 1; i < _sampleCount; i++)
        {
            float tCurr = i / (float)(_sampleCount - 1);
            float tPrev = (i - 1) / (float)(_sampleCount - 1);
            Vector2 currPoint = EvaluatePoint(i, rect, centerY, halfHeight);

            Vector2 dir = currPoint - prevPoint;
            float len = dir.magnitude;
            if (len > 0.0001f)
            {
                dir /= len;
                Vector2 normal = new Vector2(-dir.y, dir.x) * halfThickness;

                Color32 c0 = WithAlpha(baseColor, Mathf.Lerp(_tailMinAlpha, 1f, tPrev));
                Color32 c1 = WithAlpha(baseColor, Mathf.Lerp(_tailMinAlpha, 1f, tCurr));

                int vertStart = vh.currentVertCount;
                vh.AddVert(prevPoint - normal, c0, Vector4.zero);
                vh.AddVert(prevPoint + normal, c0, Vector4.zero);
                vh.AddVert(currPoint + normal, c1, Vector4.zero);
                vh.AddVert(currPoint - normal, c1, Vector4.zero);

                vh.AddTriangle(vertStart, vertStart + 1, vertStart + 2);
                vh.AddTriangle(vertStart + 2, vertStart + 3, vertStart);
            }

            prevPoint = currPoint;
        }
    }

    private Vector2 EvaluatePoint(int index, Rect rect, float centerY, float halfHeight)
    {
        float xNorm = index / (float)(_sampleCount - 1);
        float x = Mathf.Lerp(rect.xMin, rect.xMax, xNorm);

        float cycleT = (xNorm * _cyclesVisible) - _scrollPhase;
        cycleT -= Mathf.Floor(cycleT);

        float waveY = EvaluatePQRST(cycleT);

        if (_jitterAmount > 0.001f)
        {
            float noise = (Mathf.PerlinNoise(xNorm * 24f + _noiseTimer * 18f, _noiseTimer * 7f) - 0.5f) * 2f;
            waveY += noise * _jitterAmount * 0.35f;
        }

        waveY = Mathf.Clamp(waveY, -1f, 1f);
        return new Vector2(x, centerY + waveY * halfHeight);
    }

    private static float EvaluatePQRST(float t)
    {
        // P-�����
        if (t >= 0.06f && t < 0.16f)
        {
            float u = (t - 0.06f) / 0.10f;
            return Mathf.Sin(u * Mathf.PI) * 0.16f;
        }
        // Q-������
        if (t >= 0.21f && t < 0.24f)
        {
            float u = (t - 0.21f) / 0.03f;
            return -Mathf.Sin(u * Mathf.PI) * 0.20f;
        }
        // R-���
        if (t >= 0.24f && t < 0.29f)
        {
            float u = (t - 0.24f) / 0.05f;
            return (u < 0.5f ? (u * 2f) : (2f - u * 2f)) * 1.0f;
        }
        // S-������
        if (t >= 0.29f && t < 0.34f)
        {
            float u = (t - 0.29f) / 0.05f;
            return -Mathf.Sin(u * Mathf.PI) * 0.34f;
        }
        // T-�����
        if (t >= 0.44f && t < 0.58f)
        {
            float u = (t - 0.44f) / 0.14f;
            return Mathf.Sin(u * Mathf.PI) * 0.26f;
        }
        return 0f;
    }

    private static Color32 WithAlpha(Color c, float alphaFactor)
    {
        return new Color(c.r, c.g, c.b, c.a * alphaFactor);
    }
}
```

### Файл: `SanityPulseHUD.cs` (Assets/Scripts/UI/SanityPulseHUD.cs)
```csharp
using TMPro;
using UnityEngine;
using UnityEngine.UI;

public class SanityPulseHUD : MonoBehaviour
{
    private enum StressZone
    {
        None = -1,
        Calm = 0,
        Tense = 1,
        Panic = 2,
        Doom = 3
    }

    [Header("�������� ������")]
    [SerializeField] private GameShiftController _shiftController;

    [Header("�������� HUD")]
    [SerializeField] private RectTransform _hudRoot;
    [SerializeField] private RectTransform _heartIconRect;
    [SerializeField] private Graphic _heartIconGraphic;
    [SerializeField] private ECGLineGraphic _ecgLine;
    [SerializeField] private TextMeshProUGUI _bpmText;
    [SerializeField] private TextMeshProUGUI _stateLabelText;
    [SerializeField] private TextMeshProUGUI _sanityPercentText;

    [Header("������ � ����� ���")]
    [SerializeField] private float _highSanityThreshold = 70f;
    [SerializeField] private float _lowSanityThreshold = 35f;
    [SerializeField] private Color _calmColor = new Color(0.24f, 1.0f, 0.48f, 1f);
    [SerializeField] private Color _tenseColor = new Color(1.0f, 0.72f, 0.15f, 1f);
    [SerializeField] private Color _panicColor = new Color(1.0f, 0.18f, 0.18f, 1f);

    [Header("�������� ������ (BPM)")]
    [SerializeField] private float _calmBpmMin = 60f;
    [SerializeField] private float _calmBpmMax = 70f;
    [SerializeField] private float _tenseBpmMin = 85f;
    [SerializeField] private float _tenseBpmMax = 115f;
    [SerializeField] private float _panicBpmMin = 130f;
    [SerializeField] private float _panicBpmMax = 178f;

    [Header("�������� ������ � ��������")]
    [SerializeField] private float _iconBaseScale = 1f;
    [SerializeField] private float _iconBeatPeakScale = 1.26f;
    [SerializeField] private float _panicShakeAmplitude = 3.2f;
    [SerializeField] private float _valueSmoothSpeed = 4.5f;

    private float _targetConditionPercent = 80f;
    private float _smoothedCondition = 80f;
    private float _displaySanityPercent = 80f;
    private float _currentBpm = 65f;
    private float _beatPhase;
    private float _ecgScrollPhase;

    private int _lastDisplayedBpm = -1;
    private int _lastDisplayedSanityInt = -1;
    private StressZone _lastZone = StressZone.None;
    private Vector2 _baseAnchoredPosition;
    private bool _basePositionCaptured;

    private void Awake()
    {
        CaptureBasePosition();
    }

    private void OnEnable()
    {
        CaptureBasePosition();

        if (_shiftController != null)
        {
            _shiftController.OnEffectiveConditionChanged += SetConditionPercent;
            _shiftController.OnSanityChanged += SetSanityReadoutPercent;

            _targetConditionPercent = _shiftController.CurrentEffectiveConditionPercent;
            _smoothedCondition = _targetConditionPercent;
            _displaySanityPercent = _shiftController.CurrentSanityPercent;
        }

        UpdateVisualsImmediate(_smoothedCondition);
    }

    private void OnDisable()
    {
        if (_shiftController != null)
        {
            _shiftController.OnEffectiveConditionChanged -= SetConditionPercent;
            _shiftController.OnSanityChanged -= SetSanityReadoutPercent;
        }
    }

    private void CaptureBasePosition()
    {
        if (!_basePositionCaptured && _hudRoot != null)
        {
            _baseAnchoredPosition = _hudRoot.anchoredPosition;
            _basePositionCaptured = true;
        }
    }

    public void SetSanityPercent(float sanityPercent)
    {
        SetConditionPercent(sanityPercent);
        SetSanityReadoutPercent(sanityPercent);
    }

    public void SetConditionPercent(float conditionPercent)
    {
        _targetConditionPercent = Mathf.Clamp(conditionPercent, 0f, 100f);
    }

    public void SetSanityReadoutPercent(float sanityPercent)
    {
        _displaySanityPercent = Mathf.Clamp(sanityPercent, 0f, 100f);
    }

    private void Update()
    {
        _smoothedCondition = Mathf.Lerp(_smoothedCondition, _targetConditionPercent, Time.deltaTime * _valueSmoothSpeed);
        UpdateVisualsImmediate(_smoothedCondition);
    }

    private void UpdateVisualsImmediate(float condition)
    {
        StressZone zone = GetZone(condition);
        Color zoneColor = GetZoneColor(zone);
        float targetBpm = CalculateTargetBpm(condition, zone);
        _currentBpm = Mathf.Lerp(_currentBpm, targetBpm, Time.deltaTime * _valueSmoothSpeed);

        float beatsPerSecond = _currentBpm / 60f;
        _beatPhase += Time.deltaTime * beatsPerSecond;
        if (_beatPhase >= 1f) _beatPhase -= Mathf.Floor(_beatPhase);

        _ecgScrollPhase += Time.deltaTime * beatsPerSecond;
        if (_ecgScrollPhase >= 1000f) _ecgScrollPhase -= 1000f;

        if (_heartIconRect != null)
        {
            float pulseCurve = EvaluateHeartbeatScale(_beatPhase);
            float scale = Mathf.Lerp(_iconBaseScale, _iconBeatPeakScale, pulseCurve);
            _heartIconRect.localScale = new Vector3(scale, scale, 1f);
        }

        if (_heartIconGraphic != null && _heartIconGraphic.color != zoneColor)
        {
            _heartIconGraphic.color = zoneColor;
        }

        if (_ecgLine != null)
        {
            float jitter = (zone == StressZone.Panic || zone == StressZone.Doom)
                ? Mathf.InverseLerp(_lowSanityThreshold, 0f, condition)
                : 0f;
            _ecgLine.UpdateWave(_ecgScrollPhase, jitter, zoneColor);
        }

        int roundedBpm = Mathf.RoundToInt(_currentBpm);
        if (_bpmText != null)
        {
            if (roundedBpm != _lastDisplayedBpm)
            {
                _lastDisplayedBpm = roundedBpm;
                _bpmText.SetText("{0} BPM", roundedBpm);
            }
            if (_bpmText.color != zoneColor)
            {
                _bpmText.color = zoneColor;
            }
        }

        if (_sanityPercentText != null)
        {
            int roundedSanity = Mathf.RoundToInt(_displaySanityPercent);
            if (roundedSanity != _lastDisplayedSanityInt)
            {
                _lastDisplayedSanityInt = roundedSanity;
                _sanityPercentText.SetText("{0}%", roundedSanity);
            }
            if (_sanityPercentText.color != zoneColor)
            {
                _sanityPercentText.color = zoneColor;
            }
        }

        if (zone != _lastZone)
        {
            _lastZone = zone;
            if (_stateLabelText != null)
            {
                _stateLabelText.text = zone switch
                {
                    StressZone.Calm => "�����",
                    StressZone.Tense => "�������",
                    StressZone.Panic => "����������� ������",
                    StressZone.Doom => "�������������",
                    _ => string.Empty
                };
                _stateLabelText.color = zoneColor;
            }
        }

        if (_hudRoot != null)
        {
            if (zone == StressZone.Panic || zone == StressZone.Doom)
            {
                float panicStrength = Mathf.InverseLerp(_lowSanityThreshold, 0f, condition);
                float amp = _panicShakeAmplitude * (0.4f + 0.6f * panicStrength);
                float ox = (Mathf.PerlinNoise(Time.time * 34f, 0f) - 0.5f) * 2f * amp;
                float oy = (Mathf.PerlinNoise(0f, Time.time * 34f) - 0.5f) * 2f * amp;
                _hudRoot.anchoredPosition = _baseAnchoredPosition + new Vector2(ox, oy);
            }
            else if (_hudRoot.anchoredPosition != _baseAnchoredPosition)
            {
                _hudRoot.anchoredPosition = _baseAnchoredPosition;
            }
        }
    }

    private StressZone GetZone(float condition)
    {
        if (condition <= 1f) return StressZone.Doom;
        if (condition >= _highSanityThreshold) return StressZone.Calm;
        if (condition >= _lowSanityThreshold) return StressZone.Tense;
        return StressZone.Panic;
    }

    private Color GetZoneColor(StressZone zone)
    {
        return zone switch
        {
            StressZone.Calm => _calmColor,
            StressZone.Tense => _tenseColor,
            _ => _panicColor
        };
    }

    private float CalculateTargetBpm(float condition, StressZone zone)
    {
        switch (zone)
        {
            case StressZone.Calm:
                {
                    float t = Mathf.InverseLerp(100f, _highSanityThreshold, condition);
                    return Mathf.Lerp(_calmBpmMin, _calmBpmMax, t);
                }
            case StressZone.Tense:
                {
                    float t = Mathf.InverseLerp(_highSanityThreshold, _lowSanityThreshold, condition);
                    return Mathf.Lerp(_tenseBpmMin, _tenseBpmMax, t);
                }
            case StressZone.Panic:
                {
                    float t = Mathf.InverseLerp(_lowSanityThreshold, 1f, condition);
                    return Mathf.Lerp(_panicBpmMin, _panicBpmMax, t);
                }
            default:
                return _panicBpmMax;
        }
    }

    private static float EvaluateHeartbeatScale(float phase)
    {
        if (phase < 0.14f)
        {
            return Mathf.Sin((phase / 0.14f) * Mathf.PI);
        }
        if (phase >= 0.20f && phase < 0.34f)
        {
            return Mathf.Sin(((phase - 0.20f) / 0.14f) * Mathf.PI) * 0.65f;
        }
        return 0f;
    }
}
```

### Файл: `UISoundPlayer.cs` (Assets/Scripts/UI/UISoundPlayer.cs)
```csharp
using UnityEngine;

public class UISoundPlayer : MonoBehaviour
{
    [SerializeField] private AudioSource _sfxSource;
    [SerializeField] private AudioClip _clickClip;
    [SerializeField] private AudioClip _shutterClip;
    [SerializeField] private AudioClip _radioClip;

    public void PlayClick()
    {
        if (_sfxSource != null && _clickClip != null)
            _sfxSource.PlayOneShot(_clickClip);
    }

    public void PlayShutter()
    {
        if (_sfxSource != null && _shutterClip != null)
            _sfxSource.PlayOneShot(_shutterClip);
    }

    public void PlayRadio()
    {
        if (_sfxSource != null && _radioClip != null)
            _sfxSource.PlayOneShot(_radioClip);
    }
}
```

### Файл: `G.cs` (Assets/Game/Scripts/Game/G.cs)
```csharp
using AnomalyDispatch.Dialogue;
using UnityEngine;

public static class G
{
    // каждый менеджер должен быть с интерфейсом IServise
    // тут объявлять менеджеры
    //public static GameMain GameMain;

    public static CMS CMS;
    public static PlayerState PlayerState;
    public static DialogueRunner DialogueRunner;
    public static ConversationHandler ConversationHandler;
}

[DefaultExecutionOrder(-9999)]
public static class Bootstrapper
{
    private static bool _initialized = false;
    private static GameObject serviceHolder;

    // запускается перед созданием сцены
    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
    static void OnBeforeSceneLoad()
    {
        if(_initialized) return;

        serviceHolder = new GameObject("===Services===");
        Object.DontDestroyOnLoad(serviceHolder);

        // тут порядок создания
        //G.GameMain = CreateSimpleService<GameMain>();

        G.CMS = CreateSimpleService<CMS>();
        G.PlayerState = CreateSimpleService<PlayerState>();
        G.DialogueRunner = CreateSimpleService<DialogueRunner>();
        G.ConversationHandler = CreateSimpleService<ConversationHandler>();

        //можно еще так, когда сцена загружается
        //G.SceneLoader.OnLoadAction = () =>
        //{
        //    G.GameMain.Setup();
        //};

        

        _initialized = true;

    }

    private static T CreateSimpleService<T>() where T : Component, IService
    {
        GameObject g = new GameObject(typeof(T).ToString());

        g.transform.parent = serviceHolder.transform;
        T t = g.AddComponent<T>();
        t.Init();
        return g.GetComponent<T>();
    }
    
}

public interface IService
{
    public void Init();
}
```

### Файл: `PlayerState.cs` (Assets/Game/Scripts/Game/PlayerState.cs)
```csharp
using System;
using System.Collections.Generic;
using UnityEngine;

namespace AnomalyDispatch.Dialogue
{
    public class PlayerState : MonoBehaviour, IService
    {

        private readonly Dictionary<string, float> _flags = new();

        public event Action<string, float> OnFlagChanged;
        public event Action OnStateReset;

        public void Init()
        {
            
        }
        public float GetNumber(string key)
            => !string.IsNullOrEmpty(key) && _flags.TryGetValue(key, out var v) ? v : 0f;

        public bool HasFlag(string key) => GetNumber(key) >= 1f;

        public void SetNumber(string key, float value)
        {
            if (string.IsNullOrEmpty(key)) return;
            if (float.IsNaN(value) || float.IsInfinity(value)) return; // Защита состояния
            
            var prev = GetNumber(key);
            if (Mathf.Approximately(prev, value)) return;
            _flags[key] = value;
            OnFlagChanged?.Invoke(key, value);
        }

        public void SetFlag(string key, bool value) => SetNumber(key, value ? 1f : 0f);

        public void ResetAll()
        {
            _flags.Clear();
            OnStateReset?.Invoke();
        }

        public List<FlagEntry> ExportFlags()
        {
            var list = new List<FlagEntry>(_flags.Count);
            foreach (var kv in _flags) list.Add(new FlagEntry { key = kv.Key, value = kv.Value });
            return list;
        }

        public void ImportFlags(List<FlagEntry> entries)
        {
            _flags.Clear();
            if (entries == null) return;
            foreach (var e in entries) _flags[e.key] = e.value;
        }
    }

    [Serializable]
    public class FlagEntry
    {
        public string key;
        public float value;
    }
}
```

### Файл: `CMS.cs` (Assets/Game/Scripts/Game/CMS/CMS.cs)
```csharp
using UnityEngine;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System;
using AnomalyDispatch.Dialogue;

public class CMS : MonoBehaviour, IService
{
    // Data storage
    //private GameConfig gameConfig;

    private List<DialogueConversation> dialogueConversations = new List<DialogueConversation>();

    public event Action OnContentLoaded;
    public event Action OnContentReloaded;
    

    public void Init()
    {
        //очередь загрузки
        //LoadGameConfig
        LoadDialogueConversations();

        LoadAllContent();
    }
    
    public void LoadAllContent()
    {
        OnContentLoaded?.Invoke();
    }
    
    //загрузка
    // private void LoadGameConfig()
    //{
    //    gameConfig = Resources.Load<GameConfig>("GameConfig");
    //    }
    //}
    private void LoadDialogueConversations()
    {
        DialogueConversation[] dialogueConversations_ = Resources.LoadAll<DialogueConversation>("dialogueConversations");
        foreach (var dc in dialogueConversations_)
        {
            dialogueConversations.Add(dc);
        }
    }

    //получение
    //public GameConfig GetGameCongig()
    //{
        //return gameConfig;
    //}

    public DialogueConversation[] GetAllDialogueConversations()
    {
        if(dialogueConversations != null)
        {
            return dialogueConversations.ToArray();
        }
        return null;
    }

    
    public void ReloadContent()
    {
        LoadAllContent();
        OnContentReloaded?.Invoke();
    }
    
}
```

### Файл: `ConversationHandler.cs` (Assets/Game/Scripts/Gameplay/Dialogue/ConversationHandler.cs)
```csharp
using AnomalyDispatch.Dialogue;
using UnityEngine;

public class ConversationHandler : MonoBehaviour, IService
{
    private DialogueRunner runner;
    private DialogueConversation[] dialogueConversations;

    public bool ManagedExternally { get; set; }

    public void Init()
    {
        runner = G.DialogueRunner;
        dialogueConversations = G.CMS.GetAllDialogueConversations();
    }

    private void Start()
    {
        if (ManagedExternally) return;
        StartRandomConversation();
    }

    private void StartRandomConversation()
    {
        if (dialogueConversations == null || dialogueConversations.Length == 0)
        {
            Debug.LogWarning("[ConversationHandler] No dialogue");
            return;
        }

        int randomIndex = Random.Range(0, dialogueConversations.Length);
        runner.StartConversation(dialogueConversations[randomIndex]);
    }
}
```

### Файл: `DialogueConversation.cs` (Assets/Game/Scripts/Gameplay/Dialogue/DialogueConversation.cs)
```csharp
using System;
using System.Collections.Generic;
using UnityEngine;

namespace AnomalyDispatch.Dialogue
{
    [CreateAssetMenu(menuName = "Anomaly Dispatch/Dialogue Conversation", fileName = "NewConversation")]
    public class DialogueConversation : ScriptableObject
    {
        public string conversationId = "conv_01";
        public string startNodeId = "start";
        public List<DialogueNode> nodes = new();

        private Dictionary<string, DialogueNode> _lookup;

        public DialogueNode GetNode(string id)
        {
            if (string.IsNullOrEmpty(id)) return null;
            if (_lookup == null) BuildLookup();
            return _lookup.TryGetValue(id, out var node) ? node : null;
        }

        private void BuildLookup()
        {
            _lookup = new Dictionary<string, DialogueNode>();
            foreach (var n in nodes)
                if (n != null && !string.IsNullOrEmpty(n.id)) _lookup[n.id] = n;
        }

        private void OnValidate() => _lookup = null;
    }

    [Serializable]
    public class DialogueNode
    {
        public string id = "start";
        public string speaker = "Dispatcher";
        [TextArea(3, 8)] public string text;

        [Header("effects of entering a node")]
        public List<FlagEffect> onEnterEffects = new();

        [Header("Choices (if empty, proceed via nextNodeId)")]
        public List<DialogueChoice> choices = new();

        [Tooltip("Where to go when there are no elections? A void + no choices = the end of the dialogue.")]
        public string nextNodeId;

        [Header("Final")]
        public bool isEnding;
        public string endingId;

        public bool HasChoices => choices != null && choices.Count > 0;
    }

    [Serializable]
    public class DialogueChoice
    {
        [TextArea(1, 3)] public string text;
        public string targetNodeId;

        [Header("Display conditions (all must be met)")]
        public List<FlagCondition> conditions = new();

        [Header("The effects of Choice")]
        public List<FlagEffect> effects = new();

        [Tooltip("Hide the option if the condition is not met. Otherwise, show it in gray.")]
        public bool hideIfUnavailable = true;
    }

    [Serializable]
    public class FlagCondition
    {
        public string flagKey;
        public ComparisonType comparison = ComparisonType.IsTrue;
        public float value;

        public bool Evaluate(PlayerState state)
        {
            if (state == null) return true;
            float v = state.GetNumber(flagKey);
            return comparison switch
            {
                ComparisonType.IsTrue        => v >= 1f,
                ComparisonType.IsFalse       => v < 1f,
                ComparisonType.Equals        => Mathf.Approximately(v, value),
                ComparisonType.NotEquals     => !Mathf.Approximately(v, value),
                ComparisonType.Greater       => v > value,
                ComparisonType.Less          => v < value,
                ComparisonType.GreaterOrEqual => v >= value,
                ComparisonType.LessOrEqual   => v <= value,
                _ => true
            };
        }
    }

    public enum ComparisonType
    {
        IsTrue, IsFalse, Equals, NotEquals, Greater, Less, GreaterOrEqual, LessOrEqual
    }

    [Serializable]
    public class FlagEffect
    {
        public string flagKey;
        public EffectType type = EffectType.SetTrue;
        public float value;

        public void Apply(PlayerState state)
        {
            if (state == null || string.IsNullOrEmpty(flagKey)) return;
            switch (type)
            {
                case EffectType.SetTrue:  state.SetNumber(flagKey, 1f); break;
                case EffectType.SetFalse: state.SetNumber(flagKey, 0f); break;
                case EffectType.Set:      state.SetNumber(flagKey, value); break;
                case EffectType.Add:      state.SetNumber(flagKey, state.GetNumber(flagKey) + value); break;
                case EffectType.Subtract: state.SetNumber(flagKey, state.GetNumber(flagKey) - value); break;
            }
        }
    }

    public enum EffectType { SetTrue, SetFalse, Set, Add, Subtract }
}
```

### Файл: `DialogueRunner.cs` (Assets/Game/Scripts/Gameplay/Dialogue/DialogueRunner.cs)
```csharp
using System;
using UnityEngine;

namespace AnomalyDispatch.Dialogue
{
    public class DialogueRunner : MonoBehaviour, IService
    {
        private DialogueUI ui;

        public event Action<DialogueNode> OnConversationEnded;

        public DialogueConversation CurrentConversation { get; private set; }
        public DialogueNode CurrentNode { get; private set; }
        public bool IsRunning { get; private set; }

        public void Init()
        {
        }

        public void RegisterUI(DialogueUI dialogueUI)
        {
            ui = dialogueUI;
        }

        private void Start()
        {
            if (ui == null)
            {
                ui = FindFirstObjectByType<DialogueUI>();
            }
        }

        public void StartConversation(DialogueConversation conversation, string overrideStartNode = null)
        {
            if (conversation == null) { Debug.LogError("[Dialogue] Conversation is null"); return; }
            if (ui == null) { ui = FindFirstObjectByType<DialogueUI>(); }
            if (ui == null) { Debug.LogError("[Dialogue] UI is not found on the scene!"); return; }

            CurrentConversation = conversation;
            IsRunning = true;

            var startId = string.IsNullOrEmpty(overrideStartNode) ? conversation.startNodeId : overrideStartNode;
            var node = conversation.GetNode(startId);
            if (node == null)
            {
                Debug.LogError($"[Dialogue] Start node '{startId}' not found in {conversation.name}");
                EndConversation();
                return;
            }

            ui.Show();
            PresentNode(node);
        }

        public void AbortConversation()
        {
            IsRunning = false;
            if (ui != null) ui.Hide();
        }

        private void PresentNode(DialogueNode node)
        {
            if (node == null)
            {
                EndConversation();
                return;
            }

            CurrentNode = node;

            if (node.onEnterEffects != null)
                foreach (var eff in node.onEnterEffects) eff.Apply(G.PlayerState);

            ui.ShowNode(node);

            if (node.isEnding)
            {
                ui.WaitForContinue(EndConversation);
                return;
            }

            if (node.HasChoices)
            {
                ui.ShowChoices(node.choices, G.PlayerState, OnChoiceSelected);
                return;
            }

            if (string.IsNullOrEmpty(node.nextNodeId))
            {
                ui.WaitForContinue(EndConversation);
                return;
            }

            ui.WaitForContinue(() => PresentNode(CurrentConversation.GetNode(node.nextNodeId)));
        }

        private void OnChoiceSelected(DialogueChoice choice)
        {
            if (choice == null) return;

            if (choice.effects != null)
                foreach (var eff in choice.effects) eff.Apply(G.PlayerState);

            var next = CurrentConversation.GetNode(choice.targetNodeId);
            if (next == null)
            {
                Debug.LogError($"[Dialogue] Node '{choice.targetNodeId}' not found");
                EndConversation();
                return;
            }
            PresentNode(next);
        }

        private void EndConversation()
        {
            IsRunning = false;
            if (ui != null) ui.Hide();
            OnConversationEnded?.Invoke(CurrentNode);
        }
    }
}
```

### Файл: `DialogueUI.cs` (Assets/Game/Scripts/Gameplay/Dialogue/DialogueUI.cs)
```csharp
using System;
using System.Collections;
using System.Collections.Generic;
using TMPro;
using UnityEngine;
using UnityEngine.UI;

namespace AnomalyDispatch.Dialogue
{
    public class DialogueUI : MonoBehaviour
    {
        [SerializeField] private GameObject rootPanel;
        [SerializeField] private TMP_Text speakerText;
        [SerializeField] private TMP_Text bodyText;

        [SerializeField] private Transform choicesContainer;
        [SerializeField] private Button choiceButtonPrefab;

        [SerializeField] private float charsPerSecond = 45f;
        [SerializeField] private float delayBeforeChoices = 0.25f;

        private Coroutine _typeRoutine;
        private Coroutine _spawnChoicesRoutine;
        private Action _onContinue;
        private bool _isTyping;
        private bool _waitingForClick;
        private bool _waitingForChoice;
        private int _ignoreInputFrame = -1;
        private readonly List<GameObject> _spawnedChoices = new();

        private void Awake()
        {
            if (G.DialogueRunner != null)
            {
                G.DialogueRunner.RegisterUI(this);
            }

            if (rootPanel != null && (G.DialogueRunner == null || !G.DialogueRunner.IsRunning))
            {
                rootPanel.SetActive(false);
            }
        }

        public void Show() { if (rootPanel) rootPanel.SetActive(true); }
        public void Hide()
        {
            if (_typeRoutine != null) { StopCoroutine(_typeRoutine); _typeRoutine = null; }
            if (_spawnChoicesRoutine != null) { StopCoroutine(_spawnChoicesRoutine); _spawnChoicesRoutine = null; }
            _isTyping = false;
            _waitingForClick = false;
            _waitingForChoice = false;
            ClearChoices();
            if (rootPanel) rootPanel.SetActive(false);
        }

        public void ShowNode(DialogueNode node)
        {
            if (_spawnChoicesRoutine != null) { StopCoroutine(_spawnChoicesRoutine); _spawnChoicesRoutine = null; }
            ClearChoices();
            _waitingForClick = false;
            _waitingForChoice = false;
            _ignoreInputFrame = Time.frameCount;

            if (speakerText) speakerText.text = node.speaker;

            if (_typeRoutine != null) StopCoroutine(_typeRoutine);
            _typeRoutine = StartCoroutine(TypewriterRoutine(node.text));
        }

        public void WaitForContinue(Action onContinue)
        {
            _onContinue = onContinue;
            _waitingForClick = true;
        }

        public void ShowChoices(List<DialogueChoice> choices, PlayerState state, Action<DialogueChoice> onPick)
        {
            if (choicesContainer == null || choiceButtonPrefab == null)
            {
                Debug.LogError("[DialogueUI] is not configured.");
                return;
            }

            _waitingForChoice = true;
            if (_spawnChoicesRoutine != null) StopCoroutine(_spawnChoicesRoutine);
            _spawnChoicesRoutine = StartCoroutine(SpawnChoicesRoutine(choices, state, onPick));
        }

        private IEnumerator SpawnChoicesRoutine(List<DialogueChoice> choices, PlayerState state, Action<DialogueChoice> onPick)
        {
            while (_isTyping) yield return null;
            yield return new WaitForSeconds(delayBeforeChoices);

            foreach (var ch in choices)
            {
                bool available = AreConditionsMet(ch.conditions, state);
                if (!available && ch.hideIfUnavailable) continue;

                var btn = Instantiate(choiceButtonPrefab, choicesContainer);
                var label = btn.GetComponentInChildren<TMP_Text>();
                if (label) label.text = ch.text;
                btn.interactable = available;

                var captured = ch;
                btn.onClick.AddListener(() =>
                {
                    if (!_waitingForChoice) return;
                    _waitingForChoice = false;
                    _ignoreInputFrame = Time.frameCount;
                    ClearChoices();
                    onPick?.Invoke(captured);
                });

                _spawnedChoices.Add(btn.gameObject);
            }
            _spawnChoicesRoutine = null;
        }

        private static bool AreConditionsMet(List<FlagCondition> conditions, PlayerState state)
        {
            if (conditions == null) return true;
            foreach (var c in conditions)
                if (!c.Evaluate(state)) return false;
            return true;
        }

        private IEnumerator TypewriterRoutine(string text)
        {
            _isTyping = true;
            if (bodyText == null)
            {
                _isTyping = false;
                _typeRoutine = null;
                yield break;
            }

            bodyText.text = text ?? string.Empty;
            bodyText.maxVisibleCharacters = 0;
            bodyText.ForceMeshUpdate();

            int total = bodyText.textInfo.characterCount;
            int visible = Mathf.Min(1, total);
            bodyText.maxVisibleCharacters = visible;
            float acc = visible;

            while (visible < total)
            {
                acc += Time.deltaTime * charsPerSecond;
                int target = Mathf.Min(total, Mathf.FloorToInt(acc));
                if (target != visible) { visible = target; bodyText.maxVisibleCharacters = visible; }
                yield return null;
            }

            bodyText.maxVisibleCharacters = total;
            _isTyping = false;
            _typeRoutine = null;
        }

        private void SkipTypewriter()
        {
            if (_typeRoutine != null) StopCoroutine(_typeRoutine);
            if (bodyText != null) bodyText.maxVisibleCharacters = bodyText.textInfo.characterCount;
            _isTyping = false;
            _typeRoutine = null;
        }

        private void ClearChoices()
        {
            foreach (var go in _spawnedChoices) if (go) Destroy(go);
            _spawnedChoices.Clear();
        }

        private void Update()
        {
            if (Time.frameCount == _ignoreInputFrame) return;
            if (!WasClickedThisFrame() && !WasSpacePressed()) return;

            if (_isTyping) { SkipTypewriter(); return; }

            if (_waitingForClick && _onContinue != null)
            {
                var cb = _onContinue;
                _onContinue = null;
                _waitingForClick = false;
                cb();
            }
        }

        private static bool WasClickedThisFrame()
        {
#if ENABLE_INPUT_SYSTEM
            var m = UnityEngine.InputSystem.Mouse.current;
            return m != null && m.leftButton.wasPressedThisFrame;
#else
            return Input.GetMouseButtonDown(0);
#endif
        }

        private static bool WasSpacePressed()
        {
#if ENABLE_INPUT_SYSTEM
            var k = UnityEngine.InputSystem.Keyboard.current;
            return k != null && k.spaceKey.wasPressedThisFrame;
#else
            return Input.GetKeyDown(KeyCode.Space);
#endif
        }
    }
}
```

======================================================================

## 2. КОНФИГУРАЦИОННЫЕ ДАННЫЕ (ScriptableObjects)
Все созданные ассеты-конфигурации и их параметры:

### Конфиг: `Scenario_01_Shadow` [Тип: ScenarioConfig] (`Assets/Configs/Scenarios/Scenario_01_Shadow.asset`)
  - **Scenario Id** (`scenarioId`): "scenario_01_shadow"
  - **Scenario Title** (`scenarioTitle`): "Сценарий 1. Тень"
  - **Dialogue** (`dialogue`): Conv_01_Shadow
  - **Caller Notes Summary** (`callerNotesSummary`): "Звонок (Паникёр): Кленовая 20, рядом с булочной (красная дверь). Видел высокую тень под окном, фонарь во дворе горит."
  - **Target Building Id** (`targetBuildingId`): "Building_01"
  - **Clue Camera Id** (`clueCameraId`): "Camera_01"
  - **Clue Snapshot** (`clueSnapshot`): s1 (2)_0
  - **Clue Description** (`clueDescription`): "Снимок: Двор у булочной. Ветки дерева у окна, фонарь, тень от веток шевелится. Следов на земле нет, людей и существ нет."
  - **Second Snapshot Delay** (`secondSnapshotDelay`): 0,00
  - **Second Clue Snapshot** (`secondClueSnapshot`): [NULL]
  - **Second Clue Description** (`secondClueDescription`): ""
  - **Time Limit Seconds** (`timeLimitSeconds`): 0,00
  - **Timeout Sanity Delta** (`timeoutSanityDelta`): -8
  - **Timeout Report** (`timeoutReport`): "Время вышло. Помощь не успела."
  - **Step 2 Timeout Report** (`step2TimeoutReport`): "Первый этаж зачищен, но раненому никто не помог."
  - **Step 1 Rules** (`step1Rules`): ...
  - **Step 2 Rules** (`step2Rules`): ...
  - **Wrong Building Ends Scenario** (`wrongBuildingEndsScenario`): True
  - **Wrong Building Sanity Delta** (`wrongBuildingSanityDelta`): -2
  - **Wrong Building Report** (`wrongBuildingReport`): "Отряд выехал не к тому дому! Жилец в панике бросил трубку."
  - **Ignore Ending Id** (`ignoreEndingId`): ""
  - **Ignore Sanity Delta** (`ignoreSanityDelta`): 1
  - **Recall Delay Seconds** (`recallDelaySeconds`): 2,50

### Конфиг: `Scenario_02_Opletai` [Тип: ScenarioConfig] (`Assets/Configs/Scenarios/Scenario_02_Opletai.asset`)
  - **Scenario Id** (`scenarioId`): "scenario_02_opletai"
  - **Scenario Title** (`scenarioTitle`): "Сценарий 2. Оплетай"
  - **Dialogue** (`dialogue`): Conv_02_Opletai
  - **Caller Notes Summary** (`callerNotesSummary`): "Звонок (Шёпот женщины): Стены обросли тёмными нитями от пола, нога обвита, дверь не открывается. Состояние тяжёлое."
  - **Target Building Id** (`targetBuildingId`): "Building_02"
  - **Clue Camera Id** (`clueCameraId`): "Camera_02"
  - **Clue Snapshot** (`clueSnapshot`): s2 (2)_0
  - **Clue Description** (`clueDescription`): "Снимок: Двухэтажный дом, оплетённый тёмными нитями от земли до окон второго этажа. Окна и дверь затянуты. Вокруг дома нет следов. Состояние женщины: тяжёлое."
  - **Second Snapshot Delay** (`secondSnapshotDelay`): 0,00
  - **Second Clue Snapshot** (`secondClueSnapshot`): [NULL]
  - **Second Clue Description** (`secondClueDescription`): ""
  - **Time Limit Seconds** (`timeLimitSeconds`): 90,00
  - **Timeout Sanity Delta** (`timeoutSanityDelta`): -8
  - **Timeout Report** (`timeoutReport`): "Никого не успели отправить вовремя: женщина погибает."
  - **Step 2 Timeout Report** (`step2TimeoutReport`): "Первый этаж зачищен, но раненому никто не помог."
  - **Step 1 Rules** (`step1Rules`): ...
  - **Step 2 Rules** (`step2Rules`): ...
  - **Wrong Building Ends Scenario** (`wrongBuildingEndsScenario`): True
  - **Wrong Building Sanity Delta** (`wrongBuildingSanityDelta`): -2
  - **Wrong Building Report** (`wrongBuildingReport`): "Отряд прибыл по неверному адресу! Связь с женщиной потеряна."
  - **Ignore Ending Id** (`ignoreEndingId`): ""
  - **Ignore Sanity Delta** (`ignoreSanityDelta`): 1
  - **Recall Delay Seconds** (`recallDelaySeconds`): 2,50

### Конфиг: `Scenario_03_Echo` [Тип: ScenarioConfig] (`Assets/Configs/Scenarios/Scenario_03_Echo.asset`)
  - **Scenario Id** (`scenarioId`): "scenario_03_echo"
  - **Scenario Title** (`scenarioTitle`): "Сценарий 3. Эхо"
  - **Dialogue** (`dialogue`): Conv_03_Echo
  - **Caller Notes Summary** (`callerNotesSummary`): "Определитель номера: Двор с качелями. Детский голос повторяет одну и ту же фразу слово в слово."
  - **Target Building Id** (`targetBuildingId`): "Building_03"
  - **Clue Camera Id** (`clueCameraId`): "Camera_03"
  - **Clue Snapshot** (`clueSnapshot`): s3 (2)_0
  - **Clue Description** (`clueDescription`): "Снимок: Двор пуст. Ни ребёнка, ни взрослых, ни следов на земле. Качели раскачиваются."
  - **Second Snapshot Delay** (`secondSnapshotDelay`): 10,00
  - **Second Clue Snapshot** (`secondClueSnapshot`): [NULL]
  - **Second Clue Description** (`secondClueDescription`): "Второй снимок (спустя 10 сек): двор пуст, а качели качаются в том же ритме, хотя ветра нет."
  - **Time Limit Seconds** (`timeLimitSeconds`): 0,00
  - **Timeout Sanity Delta** (`timeoutSanityDelta`): -8
  - **Timeout Report** (`timeoutReport`): "Время вышло. Помощь не успела."
  - **Step 2 Timeout Report** (`step2TimeoutReport`): "Первый этаж зачищен, но раненому никто не помог."
  - **Step 1 Rules** (`step1Rules`): ...
  - **Step 2 Rules** (`step2Rules`): ...
  - **Wrong Building Ends Scenario** (`wrongBuildingEndsScenario`): True
  - **Wrong Building Sanity Delta** (`wrongBuildingSanityDelta`): -2
  - **Wrong Building Report** (`wrongBuildingReport`): "Отряд приехал не в тот двор!"
  - **Ignore Ending Id** (`ignoreEndingId`): "ignore_echo"
  - **Ignore Sanity Delta** (`ignoreSanityDelta`): 1
  - **Recall Delay Seconds** (`recallDelaySeconds`): 2,50

### Конфиг: `Scenario_04_HumanAndEvil` [Тип: ScenarioConfig] (`Assets/Configs/Scenarios/Scenario_04_HumanAndEvil.asset`)
  - **Scenario Id** (`scenarioId`): "scenario_04_human_evil"
  - **Scenario Title** (`scenarioTitle`): "Сценарий 4. Человек и нечисть"
  - **Dialogue** (`dialogue`): Conv_04_HumanAndEvil
  - **Caller Notes Summary** (`callerNotesSummary`): "Звонок (Раненый мужчина): Заперся на 2-м этаже, нога сильно кровоточит. Внизу по окну и двери кто-то скребётся. Запас времени ~75 сек!"
  - **Target Building Id** (`targetBuildingId`): "Building_04"
  - **Clue Camera Id** (`clueCameraId`): "Camera_04"
  - **Clue Snapshot** (`clueSnapshot`): s4 (2)_0
  - **Clue Description** (`clueDescription`): "Снимок: Дом с двумя этажами. На нижнем окне свежие царапины, внизу темно. На втором этаже горит свет, у окна виден силуэт человека. Нечисть слабая."
  - **Second Snapshot Delay** (`secondSnapshotDelay`): 0,00
  - **Second Clue Snapshot** (`secondClueSnapshot`): [NULL]
  - **Second Clue Description** (`secondClueDescription`): ""
  - **Time Limit Seconds** (`timeLimitSeconds`): 75,00
  - **Timeout Sanity Delta** (`timeoutSanityDelta`): -8
  - **Timeout Report** (`timeoutReport`): "Время вышло! Мужчина погибает."
  - **Step 2 Timeout Report** (`step2TimeoutReport`): "ГБР зачистило первый этаж, но раненому никто не помог — он погибает."
  - **Step 1 Rules** (`step1Rules`): ...
  - **Step 2 Rules** (`step2Rules`): ...
  - **Wrong Building Ends Scenario** (`wrongBuildingEndsScenario`): True
  - **Wrong Building Sanity Delta** (`wrongBuildingSanityDelta`): -2
  - **Wrong Building Report** (`wrongBuildingReport`): "Ошибка адреса! Помощь не успела к двухэтажному дому."
  - **Ignore Ending Id** (`ignoreEndingId`): ""
  - **Ignore Sanity Delta** (`ignoreSanityDelta`): 1
  - **Recall Delay Seconds** (`recallDelaySeconds`): 2,50

### Конфиг: `ShiftConfig` [Тип: ShiftConfig] (`Assets/Configs/ShiftConfig.asset`)
  - **Starting Currency** (`startingCurrency`): 6
  - **Starting Sanity** (`startingSanity`): 80,00
  - **Max Sanity** (`maxSanity`): 100,00
  - **Delay Before First Call** (`delayBeforeFirstCall`): 0,00
  - **Delay Between Scenarios** (`delayBetweenScenarios`): 4,00
  - **Scenarios** (`scenarios`): ...

### Конфиг: `Squad_GBR` [Тип: SquadConfig] (`Assets/Configs/Squad_GBR.asset`)
  - **Squad Id** (`squadId`): "gbr"
  - **Squad Name** (`squadName`): "ГБР"
  - **Cost** (`cost`): 1
  - **Description** (`description`): "Быстрый и дешёвый патруль. Проверяет тени, справляется со слабой нечистью."

### Конфиг: `Squad_Heavy` [Тип: SquadConfig] (`Assets/Configs/Squad_Heavy.asset`)
  - **Squad Id** (`squadId`): "heavy"
  - **Squad Name** (`squadName`): "Тяжелый отряд"
  - **Cost** (`cost`): 5
  - **Description** (`description`): "Тяжёлая огневая мощь против физических тварей вроде Оплетая."

### Конфиг: `Squad_Mage` [Тип: SquadConfig] (`Assets/Configs/Squad_Mage.asset`)
  - **Squad Id** (`squadId`): "mage"
  - **Squad Name** (`squadName`): "Знахари"
  - **Cost** (`cost`): 3
  - **Description** (`description`): "Экзорцисты против мистики, призраков и звуковых аномалий вроде Эхо."

### Конфиг: `Squad_Medic` [Тип: SquadConfig] (`Assets/Configs/Squad_Medic.asset`)
  - **Squad Id** (`squadId`): "medic"
  - **Squad Name** (`squadName`): "Скорая"
  - **Cost** (`cost`): 2
  - **Description** (`description`): "Для эвакуации раненых и помощи выжившим. Против нечисти бесполезна."

### Конфиг: `Conv_01_Shadow` [Тип: DialogueConversation] (`Assets/Game/Resources/dialogueConversations/Conv_01_Shadow.asset`)
  - **Conversation Id** (`conversationId`): "conv_01_shadow"
  - **Start Node Id** (`startNodeId`): "start"
  - **Nodes** (`nodes`): ...

### Конфиг: `Conv_02_Opletai` [Тип: DialogueConversation] (`Assets/Game/Resources/dialogueConversations/Conv_02_Opletai.asset`)
  - **Conversation Id** (`conversationId`): "conv_02_opletai"
  - **Start Node Id** (`startNodeId`): "start"
  - **Nodes** (`nodes`): ...

### Конфиг: `Conv_03_Echo` [Тип: DialogueConversation] (`Assets/Game/Resources/dialogueConversations/Conv_03_Echo.asset`)
  - **Conversation Id** (`conversationId`): "conv_03_echo"
  - **Start Node Id** (`startNodeId`): "start"
  - **Nodes** (`nodes`): ...

### Конфиг: `Conv_04_HumanAndEvil` [Тип: DialogueConversation] (`Assets/Game/Resources/dialogueConversations/Conv_04_HumanAndEvil.asset`)
  - **Conversation Id** (`conversationId`): "conv_04_human_evil"
  - **Start Node Id** (`startNodeId`): "start"
  - **Nodes** (`nodes`): ...

### Конфиг: `NewConversation` [Тип: DialogueConversation] (`Assets/Game/Resources/dialogueConversations/NewConversation.asset`)
  - **Conversation Id** (`conversationId`): "conv_01"
  - **Start Node Id** (`startNodeId`): "start"
  - **Nodes** (`nodes`): ...

### Конфиг: `InputSystem_Actions` [Тип: InputActionAsset] (`Assets/InputSystem_Actions.inputactions`)
  - **Action Maps** (`m_ActionMaps`): ...
  - **Control Schemes** (`m_ControlSchemes`): ...
  - **Is Project Wide** (`m_IsProjectWide`): False

### Конфиг: `LiberationSans SDF - Fallback` [Тип: TMP_FontAsset] (`Assets/TextMesh Pro/Resources/Fonts & Materials/LiberationSans SDF - Fallback.asset`)
  - **Version** (`m_Version`): "1.1.0"
  - **Face Info** (`m_FaceInfo`): ...
  - **Material** (`m_Material`): LiberationSans SDF Material
  - **Source Font File GUID** (`m_SourceFontFileGUID`): "e3265ab4bf004d28a9537516768c1c75"
  - **Creation Settings** (`m_CreationSettings`): ...
  - **Source Font File** (`m_SourceFontFile`): LiberationSans
  - **Source Font File Path** (`m_SourceFontFilePath`): ""
  - **Atlas Population Mode** (`m_AtlasPopulationMode`): Dynamic
  - **Internal Dynamic OS** (`InternalDynamicOS`): False
  - **Glyph Table** (`m_GlyphTable`): ...
  - **Character Table** (`m_CharacterTable`): ...
  - **Atlas Textures** (`m_AtlasTextures`): ...
  - **Atlas Texture Index** (`m_AtlasTextureIndex`): 1
  - **Is Multi Atlas Textures Enabled** (`m_IsMultiAtlasTexturesEnabled`): True
  - **Get Font Features** (`m_GetFontFeatures`): True
  - **Clear Dynamic Data On Build** (`m_ClearDynamicDataOnBuild`): True
  - **Atlas Width** (`m_AtlasWidth`): 512
  - **Atlas Height** (`m_AtlasHeight`): 512
  - **Atlas Padding** (`m_AtlasPadding`): 9
  - **Atlas Render Mode** (`m_AtlasRenderMode`): SDFAA_HINTED
  - **Used Glyph Rects** (`m_UsedGlyphRects`): ...
  - **Free Glyph Rects** (`m_FreeGlyphRects`): ...
  - **Font Feature Table** (`m_FontFeatureTable`): ...
  - **Should Reimport Font Features** (`m_ShouldReimportFontFeatures`): False
  - **Fallback Font Asset Table** (`m_FallbackFontAssetTable`): ...
  - **Font Weight Table** (`m_FontWeightTable`): ...
  - **Font Weights** (`fontWeights`): ...
  - **Normal Style** (`normalStyle`): 0,00
  - **Normal Spacing Offset** (`normalSpacingOffset`): 0,00
  - **Bold Style** (`boldStyle`): 0,75
  - **Bold Spacing** (`boldSpacing`): 7,00
  - **Italic Style** (`italicStyle`): 35
  - **Tab Size** (`tabSize`): 10
  - **Font Info** (`m_fontInfo`): ...
  - **Glyph Info List** (`m_glyphInfoList`): ...
  - **Kerning Table** (`m_KerningTable`): ...
  - **Fallback Font Assets** (`fallbackFontAssets`): ...
  - **Atlas** (`atlas`): [NULL]

### Конфиг: `LiberationSans SDF` [Тип: TMP_FontAsset] (`Assets/TextMesh Pro/Resources/Fonts & Materials/LiberationSans SDF.asset`)
  - **Version** (`m_Version`): "1.1.0"
  - **Face Info** (`m_FaceInfo`): ...
  - **Material** (`m_Material`): LiberationSans SDF Material
  - **Source Font File GUID** (`m_SourceFontFileGUID`): "e3265ab4bf004d28a9537516768c1c75"
  - **Creation Settings** (`m_CreationSettings`): ...
  - **Source Font File** (`m_SourceFontFile`): [NULL]
  - **Source Font File Path** (`m_SourceFontFilePath`): ""
  - **Atlas Population Mode** (`m_AtlasPopulationMode`): Static
  - **Internal Dynamic OS** (`InternalDynamicOS`): False
  - **Glyph Table** (`m_GlyphTable`): ...
  - **Character Table** (`m_CharacterTable`): ...
  - **Atlas Textures** (`m_AtlasTextures`): ...
  - **Atlas Texture Index** (`m_AtlasTextureIndex`): 0
  - **Is Multi Atlas Textures Enabled** (`m_IsMultiAtlasTexturesEnabled`): False
  - **Get Font Features** (`m_GetFontFeatures`): True
  - **Clear Dynamic Data On Build** (`m_ClearDynamicDataOnBuild`): False
  - **Atlas Width** (`m_AtlasWidth`): 1024
  - **Atlas Height** (`m_AtlasHeight`): 1024
  - **Atlas Padding** (`m_AtlasPadding`): 9
  - **Atlas Render Mode** (`m_AtlasRenderMode`): SDFAA_HINTED
  - **Used Glyph Rects** (`m_UsedGlyphRects`): ...
  - **Free Glyph Rects** (`m_FreeGlyphRects`): ...
  - **Font Feature Table** (`m_FontFeatureTable`): ...
  - **Should Reimport Font Features** (`m_ShouldReimportFontFeatures`): False
  - **Fallback Font Asset Table** (`m_FallbackFontAssetTable`): ...
  - **Font Weight Table** (`m_FontWeightTable`): ...
  - **Font Weights** (`fontWeights`): ...
  - **Normal Style** (`normalStyle`): 0,00
  - **Normal Spacing Offset** (`normalSpacingOffset`): 0,00
  - **Bold Style** (`boldStyle`): 0,75
  - **Bold Spacing** (`boldSpacing`): 7,00
  - **Italic Style** (`italicStyle`): 35
  - **Tab Size** (`tabSize`): 10
  - **Font Info** (`m_fontInfo`): ...
  - **Glyph Info List** (`m_glyphInfoList`): ...
  - **Kerning Table** (`m_KerningTable`): ...
  - **Fallback Font Assets** (`fallbackFontAssets`): ...
  - **Atlas** (`atlas`): [NULL]

### Конфиг: `EmojiOne` [Тип: TMP_SpriteAsset] (`Assets/TextMesh Pro/Resources/Sprite Assets/EmojiOne.asset`)
  - **Version** (`m_Version`): "1.1.0"
  - **Face Info** (`m_FaceInfo`): ...
  - **Material** (`m_Material`): TextMeshPro/Sprite
  - **Sprite Sheet** (`spriteSheet`): EmojiOne
  - **Sprite Character Table** (`m_SpriteCharacterTable`): ...
  - **Glyph Table** (`m_GlyphTable`): ...
  - **Sprite Info List** (`spriteInfoList`): ...
  - **Fallback Sprite Assets** (`fallbackSpriteAssets`): ...

### Конфиг: `Default Style Sheet` [Тип: TMP_StyleSheet] (`Assets/TextMesh Pro/Resources/Style Sheets/Default Style Sheet.asset`)
  - **Style List** (`m_StyleList`): ...

### Конфиг: `TMP Settings` [Тип: TMP_Settings] (`Assets/TextMesh Pro/Resources/TMP Settings.asset`)
  - **Asset Version** (`assetVersion`): "2"
  - **Text Wrapping Mode** (`m_TextWrappingMode`): Normal
  - **Enable Kerning** (`m_enableKerning`): True
  - **Active Font Features** (`m_ActiveFontFeatures`): ...
  - **Enable Extra Padding** (`m_enableExtraPadding`): False
  - **Enable Tint All Sprites** (`m_enableTintAllSprites`): False
  - **Enable Parse Escape Characters** (`m_enableParseEscapeCharacters`): True
  - **Enable Raycast Target** (`m_EnableRaycastTarget`): True
  - **Get Font Features At Runtime** (`m_GetFontFeaturesAtRuntime`): True
  - **Missing Glyph Character** (`m_missingGlyphCharacter`): 0
  - **Clear Dynamic Data On Build** (`m_ClearDynamicDataOnBuild`): True
  - **Warnings Disabled** (`m_warningsDisabled`): False
  - **Default Font Asset** (`m_defaultFontAsset`): LiberationSans SDF
  - **Default Font Asset Path** (`m_defaultFontAssetPath`): "Fonts & Materials/"
  - **Default Font Size** (`m_defaultFontSize`): 36,00
  - **Default Auto Size Min Ratio** (`m_defaultAutoSizeMinRatio`): 0,50
  - **Default Auto Size Max Ratio** (`m_defaultAutoSizeMaxRatio`): 2,00
  - **Default Text Mesh Pro Text Container Size** (`m_defaultTextMeshProTextContainerSize`): ...
  - **Default Text Mesh Pro UI Text Container Size** (`m_defaultTextMeshProUITextContainerSize`): ...
  - **Auto Size Text Container** (`m_autoSizeTextContainer`): False
  - **Is Text Object Scale Static** (`m_IsTextObjectScaleStatic`): False
  - **Fallback Font Assets** (`m_fallbackFontAssets`): ...
  - **Match Material Preset** (`m_matchMaterialPreset`): True
  - **Hide Sub Text Objects** (`m_HideSubTextObjects`): False
  - **Default Sprite Asset** (`m_defaultSpriteAsset`): EmojiOne
  - **Default Sprite Asset Path** (`m_defaultSpriteAssetPath`): "Sprite Assets/"
  - **Enable Emoji Support** (`m_enableEmojiSupport`): True
  - **Missing Character Sprite Unicode** (`m_MissingCharacterSpriteUnicode`): 0
  - **Emoji Fallback Text Assets** (`m_EmojiFallbackTextAssets`): ...
  - **Default Color Gradient Presets Path** (`m_defaultColorGradientPresetsPath`): "Color Gradient Presets/"
  - **Default Style Sheet** (`m_defaultStyleSheet`): Default Style Sheet
  - **Style Sheets Resource Path** (`m_StyleSheetsResourcePath`): ""
  - **Leading Characters** (`m_leadingCharacters`): LineBreaking Leading Characters
  - **Following Characters** (`m_followingCharacters`): LineBreaking Following Characters
  - **Use Modern Hangul Line Breaking Rules** (`m_UseModernHangulLineBreakingRules`): False

======================================================================

## 3. ИЕРАРХИЯ СЦЕНЫ И ПРИВЯЗКИ В ИНСПЕКТОРЕ
Структура объектов сцены '0' со всеми связями:

? **Directional Light** [Disabled] (Layer: Default)
   • Component: `Light`
      ?? Type = Directional
      ?? Intensity = 0,00
      ?? Range = 10,00
      ?? Spot Angle = 30,00
      ?? Inner Spot Angle = 21,80
      ?? Cookie: **[NULL / НЕ НАЗНАЧЕНО]**
      ?? Draw Halo = False
      ?? Flare: **[NULL / НЕ НАЗНАЧЕНО]**
      ?? Render Mode = Auto
      ?? Rendering Layer Mask = 1
      ?? Lightmapping = Realtime
      ?? Light Shadow Caster Mode = 0
      ?? Bounce Intensity = 1,00
      ?? Color Temperature = 5000,00
      ?? Use Color Temperature = True
      ?? Use Bounding Sphere Override = False
      ?? Use View Frustum For Shadow Caster Cull = True
      ?? Force Visible = False
      ?? Shadow Radius = 0,00
      ?? Shadow Angle = 0,00
      ?? Light Unit = 1
      ?? Lux At Distance = 1,00
      ?? Enable Spot Reflector = True
   • Component: `UniversalAdditionalLightData`
      ?? Use Pipeline Settings = True
      ?? Additional Lights Shadow Resolution Tier = 2
      ?? Custom Shadow Layers = False
      ?? Soft Shadow Quality = Low
      ?? Version = Rendering Layers Mask
      ?? Light Layer Mask = Light Layer Default
      ?? Shadow Layer Mask = Light Layer Default
      ?? Rendering Layers = 1
      ?? Shadow Rendering Layers = 1
? **Global Volume** [Active] (Layer: Default)
   • Component: `Volume`
      ?? Is Global = True
      ?? Priority = 0,00
      ?? Blend Distance = 0,00
      ?? Weight = 1,00
      ?? Shared Profile: `SampleSceneProfile` (VolumeProfile)
? **room** [Active] (Layer: Default)
   ??? **blockout** [Active] (Layer: Default)
      ??? **floor** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **ceiling** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **wall 1** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **wall 2** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **wall 3** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **wall 4** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **Point Light 1** [Active] (Layer: Default)
         • Component: `Light`
            ?? Type = Point
            ?? Intensity = 5,00
            ?? Range = 20,65
            ?? Spot Angle = 30,00
            ?? Inner Spot Angle = 21,80
            ?? Cookie: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Draw Halo = False
            ?? Flare: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Render Mode = Auto
            ?? Rendering Layer Mask = 1
            ?? Lightmapping = Realtime
            ?? Light Shadow Caster Mode = 0
            ?? Bounce Intensity = 1,00
            ?? Color Temperature = 6570,00
            ?? Use Color Temperature = False
            ?? Use Bounding Sphere Override = False
            ?? Use View Frustum For Shadow Caster Cull = True
            ?? Force Visible = False
            ?? Shadow Radius = 0,00
            ?? Shadow Angle = 0,00
            ?? Light Unit = 1
            ?? Lux At Distance = 1,00
            ?? Enable Spot Reflector = True
         • Component: `UniversalAdditionalLightData`
            ?? Use Pipeline Settings = True
            ?? Additional Lights Shadow Resolution Tier = 2
            ?? Custom Shadow Layers = False
            ?? Soft Shadow Quality = Use settings from Render Pipeline Asset
            ?? Version = Rendering Layers Mask
            ?? Light Layer Mask = Light Layer Default
            ?? Shadow Layer Mask = Light Layer Default
            ?? Rendering Layers = 1
            ?? Shadow Rendering Layers = 1
      ??? **Point Light 1 (1)** [Active] (Layer: Default)
         • Component: `Light`
            ?? Type = Point
            ?? Intensity = 5,00
            ?? Range = 20,65
            ?? Spot Angle = 30,00
            ?? Inner Spot Angle = 21,80
            ?? Cookie: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Draw Halo = False
            ?? Flare: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Render Mode = Auto
            ?? Rendering Layer Mask = 1
            ?? Lightmapping = Realtime
            ?? Light Shadow Caster Mode = 0
            ?? Bounce Intensity = 1,00
            ?? Color Temperature = 6570,00
            ?? Use Color Temperature = False
            ?? Use Bounding Sphere Override = False
            ?? Use View Frustum For Shadow Caster Cull = True
            ?? Force Visible = False
            ?? Shadow Radius = 0,00
            ?? Shadow Angle = 0,00
            ?? Light Unit = 1
            ?? Lux At Distance = 1,00
            ?? Enable Spot Reflector = True
         • Component: `UniversalAdditionalLightData`
            ?? Use Pipeline Settings = True
            ?? Additional Lights Shadow Resolution Tier = 2
            ?? Custom Shadow Layers = False
            ?? Soft Shadow Quality = Use settings from Render Pipeline Asset
            ?? Version = Rendering Layers Mask
            ?? Light Layer Mask = Light Layer Default
            ?? Shadow Layer Mask = Light Layer Default
            ?? Rendering Layers = 1
            ?? Shadow Rendering Layers = 1
   ??? **Table** [Active] (Layer: Default)
      ??? **Cube.001** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube.001` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Cube.003** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube.003` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Cube.004** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube.004` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
   ??? **door** [Active] (Layer: Default)
      ??? **Cube** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Cube.001** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube.001` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
   ??? **TV1** [Active] (Layer: Default)
      ??? **UI_MONITOR_LEFT** [Active] (Layer: Default)
         ??? **Canvas_LeftMonitor** [Active] (Layer: UI)
            • Component: `Canvas`
               ?? Render Mode = World Space
               ?? Camera: `Main Camera` (Camera)
               ?? Plane Distance = 100,00
               ?? Pixel Perfect = False
               ?? Receives Events = True
               ?? Override Sorting = False
               ?? Override Pixel Perfect = False
               ?? Sorting Bucket Normalized Size = 0,00
               ?? Vertex Color Always Gamma Space = False
               ?? Additional Shader Channels Flag = -1
               ?? Update Rect Transform For Standalone = Enabled
            • Component: `CanvasScaler`
               ?? Ui Scale Mode = Constant Pixel Size
               ?? Reference Pixels Per Unit = 100,00
               ?? Scale Factor = 1,00
               ?? Screen Match Mode = Match Width Or Height
               ?? Match Width Or Height = 0,00
               ?? Physical Unit = Points
               ?? Fallback Screen DPI = 96,00
               ?? Default Sprite DPI = 96,00
               ?? Dynamic Pixels Per Unit = 1,00
               ?? Preset Info Is World = True
            • Component: `GraphicRaycaster`
               ?? Ignore Reversed Graphics = True
               ?? Blocking Objects = None
            • Component: `LeftMonitorShopController`
               ?? Right Map Monitor: `Canvas_RightMonitor` (RightMonitorMapController)
               ?? Shift Controller: `GameShiftController` (GameShiftController)
               ?? Currency Text: `Text_Currency` (TextMeshProUGUI)
               ?? Timer Text: `Text_Timer` (TextMeshProUGUI)
               ?? Timer Container: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Dispatch Button: `Btn_DispatchSquad` (Button)
               ?? Dispatch Btn Text: `Text (TMP)` (TextMeshProUGUI)
               ?? Report Log Text: `Text_ReportLog` (TextMeshProUGUI)
            ??? **Panel_Currency** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `Background` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               ??? **Image** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Type = Simple
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
               ??? **Text_Currency** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Text = "БЮДЖЕТ: 150"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 60,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                     • Component: `LayoutElement`
                        ?? Ignore Layout = True
                        ?? Min Width = -1,00
                        ?? Min Height = -1,00
                        ?? Preferred Width = -1,00
                        ?? Preferred Height = -1,00
                        ?? Flexible Width = -1,00
                        ?? Flexible Height = -1,00
                        ?? Layout Priority = 1
                     • Component: `TMP_SubMeshUI`
                        ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Is Default Material = False
                        ?? Padding = 1,25
                        ?? Text Component: `Text_Currency` (TextMeshProUGUI)
                        ?? Material Reference Index = 1
            ??? **Btn_GBR** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_GBR` (Image)
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "1"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 70,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ??? **Btn_Medic** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_Medic` (Image)
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "2"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 70,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ??? **Btn_Mage** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_Mage` (Image)
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "3"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 70,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ??? **Btn_Heavy** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_Heavy` (Image)
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "4"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 70,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ??? **Image_ReportLog** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Type = Simple
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               ??? **Text_ReportLog** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "Отчет"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 70,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                     • Component: `LayoutElement`
                        ?? Ignore Layout = True
                        ?? Min Width = -1,00
                        ?? Min Height = -1,00
                        ?? Preferred Width = -1,00
                        ?? Preferred Height = -1,00
                        ?? Flexible Width = -1,00
                        ?? Flexible Height = -1,00
                        ?? Layout Priority = 1
                     • Component: `TMP_SubMeshUI`
                        ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Is Default Material = False
                        ?? Padding = 1,25
                        ?? Text Component: `Text_ReportLog` (TextMeshProUGUI)
                        ?? Material Reference Index = 1
            ??? **Btn_DispatchSquad** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_DispatchSquad` (Image)
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "Отправить"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 49,60
                     ?? Font Size Base = 70,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 10,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                     • Component: `LayoutElement`
                        ?? Ignore Layout = True
                        ?? Min Width = -1,00
                        ?? Min Height = -1,00
                        ?? Preferred Width = -1,00
                        ?? Preferred Height = -1,00
                        ?? Flexible Width = -1,00
                        ?? Flexible Height = -1,00
                        ?? Layout Priority = 1
                     • Component: `TMP_SubMeshUI`
                        ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Is Default Material = False
                        ?? Padding = 1,25
                        ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                        ?? Material Reference Index = 1
            ??? **Text_Timer** [Active] (Layer: UI)
               • Component: `TextMeshProUGUI`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = False
                  ?? Maskable = True
                  ?? Text = "ВРЕМЯ: 75 с"
                  ?? Is Right To Left = False
                  ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                  ?? Shared Material: `LiberationSans SDF Material` (Material)
                  ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Enable Vertex Gradient = False
                  ?? Color Mode = Four Corners Gradient
                  ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Tint All Sprites = False
                  ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Text Style Hash Code = -1183493901
                  ?? Override Html Colors = False
                  ?? Font Size = 51,55
                  ?? Font Size Base = 36,00
                  ?? Font Weight = Regular
                  ?? Enable Auto Sizing = True
                  ?? Font Size Min = 10,00
                  ?? Font Size Max = 72,00
                  ?? Font Style = Normal
                  ?? Horizontal Alignment = Center
                  ?? Vertical Alignment = Top
                  ?? Text Alignment = Converted
                  ?? Character Spacing = 0,00
                  ?? Character Horizontal Scale = 1,00
                  ?? Word Spacing = 0,00
                  ?? Line Spacing = 0,00
                  ?? Line Spacing Max = 0,00
                  ?? Paragraph Spacing = 0,00
                  ?? Char Width Max Adj = 0,00
                  ?? Text Wrapping Mode = Normal
                  ?? Word Wrapping Ratios = 0,40
                  ?? Overflow Mode = Overflow
                  ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Enable Kerning = False
                  ?? Enable Extra Padding = False
                  ?? Check Padding Required = False
                  ?? Is Rich Text = True
                  ?? Emoji Fallback Support = True
                  ?? Parse Ctrl Characters = True
                  ?? Is Orthographic = True
                  ?? Is Culling Enabled = False
                  ?? Horizontal Mapping = Character
                  ?? Vertical Mapping = Character
                  ?? Uv Line Offset = 0,00
                  ?? Geometry Sorting Order = Normal
                  ?? Is Text Object Scale Static = False
                  ?? Vertex Buffer Auto Size Reduction = False
                  ?? Use Max Visible Descender = True
                  ?? Page To Display = 1
                  ?? Is Using Legacy Animation Component = False
                  ?? Is Volumetric Text = False
                  ?? Has Font Asset Changed = False
                  ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                  • Component: `LayoutElement`
                     ?? Ignore Layout = True
                     ?? Min Width = -1,00
                     ?? Min Height = -1,00
                     ?? Preferred Width = -1,00
                     ?? Preferred Height = -1,00
                     ?? Flexible Width = -1,00
                     ?? Flexible Height = -1,00
                     ?? Layout Priority = 1
                  • Component: `TMP_SubMeshUI`
                     ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                     ?? Is Default Material = False
                     ?? Padding = 1,25
                     ?? Text Component: `Text_Timer` (TextMeshProUGUI)
                     ?? Material Reference Index = 1
      ??? **Cube** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
         • Component: `BoxCollider`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Layer Override Priority = 0
            ?? Is Trigger = False
            ?? Provides Contacts = False
      ??? **ekran** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `ekran` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **knopka1** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `knopka1` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **knopka2** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `knopka2` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **knopka3** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `knopka3` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **knopka4** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `knopka4` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **noga1** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `noga1` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **noga2** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `noga2` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **noga3** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `noga3` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **noga4** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `noga4` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **ruchka** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `ruchka` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **telik** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `telik` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
   ??? **TV2** [Active] (Layer: Default)
      ??? **UI_MONITOR_RIGHT** [Active] (Layer: Default)
         ??? **Canvas_RightMonitor** [Active] (Layer: UI)
            • Component: `Canvas`
               ?? Render Mode = World Space
               ?? Camera: `Main Camera` (Camera)
               ?? Plane Distance = 100,00
               ?? Pixel Perfect = False
               ?? Receives Events = True
               ?? Override Sorting = False
               ?? Override Pixel Perfect = False
               ?? Sorting Bucket Normalized Size = 0,00
               ?? Vertex Color Always Gamma Space = False
               ?? Additional Shader Channels Flag = -1
               ?? Update Rect Transform For Standalone = Enabled
            • Component: `CanvasScaler`
               ?? Ui Scale Mode = Constant Pixel Size
               ?? Reference Pixels Per Unit = 100,00
               ?? Scale Factor = 1,00
               ?? Screen Match Mode = Match Width Or Height
               ?? Match Width Or Height = 0,00
               ?? Physical Unit = Points
               ?? Fallback Screen DPI = 96,00
               ?? Default Sprite DPI = 96,00
               ?? Dynamic Pixels Per Unit = 1,00
               ?? Preset Info Is World = True
            • Component: `GraphicRaycaster`
               ?? Ignore Reversed Graphics = True
               ?? Blocking Objects = None
            • Component: `RightMonitorMapController`
               ?? Snapshot Btn Canvas Group: `Btn_TakeSnapshot  ` (CanvasGroup)
               ?? Take Snapshot Button: `Btn_TakeSnapshot  ` (Button)
               ?? Snapshot Display Image: `SnapshotDisplay` (Image)
               ?? No Signal Placeholder: `NoSignalPlaceholder` (GameObject)
               ?? Screen Flash Image: `FlashImage` (Image)
               ?? Snapshot Description Text: `Text_SnapshotDesc` (TextMeshProUGUI)
               ?? Zoom Toggle Button: `Btn_ZoomSnapshot` (Button)
               ?? Zoom Button Text: `Text (TMP)` (TextMeshProUGUI)
               ?? Zoomed Scale = 2,00
               ?? Camera Status Text: `Camera Status Text` (TextMeshProUGUI)
               ?? Target Building Text: `Target Building Text` (TextMeshProUGUI)
            ??? **SnapshotViewport** [Active] (Layer: UI)
               • Component: `RectMask2D`
               ??? **SnapshotDisplay** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: `Background` (Sprite)
                     ?? Type = Sliced
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
               ??? **NoSignalPlaceholder** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: `depositphotos_63321401-stock-photo-no-signal-on-tv-screen_0` (Sprite)
                     ?? Type = Simple
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
            ??? **Btn_ZoomSnapshot** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_ZoomSnapshot` (Image)
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Text = "Увеличить"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 38,70
                     ?? Font Size Base = 24,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                     • Component: `LayoutElement`
                        ?? Ignore Layout = True
                        ?? Min Width = -1,00
                        ?? Min Height = -1,00
                        ?? Preferred Width = -1,00
                        ?? Preferred Height = -1,00
                        ?? Flexible Width = -1,00
                        ?? Flexible Height = -1,00
                        ?? Layout Priority = 1
                     • Component: `TMP_SubMeshUI`
                        ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Is Default Material = False
                        ?? Padding = 1,25
                        ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                        ?? Material Reference Index = 1
            ??? **FlashImage** [Disabled] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Type = Simple
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
            ??? **Btn_TakeSnapshot  ** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: `UISprite` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               • Component: `Button`
                  ?? Transition = Color Tint
                  ?? Interactable = True
                  ?? Target Graphic: `Btn_TakeSnapshot  ` (Image)
               • Component: `CanvasGroup`
                  ?? Alpha = 1,00
                  ?? Interactable = True
                  ?? Blocks Raycasts = True
                  ?? Ignore Parent Groups = False
               ??? **Text (TMP)** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Text = "Сделать снимок"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 50,00
                     ?? Font Size Base = 50,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = False
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                     • Component: `LayoutElement`
                        ?? Ignore Layout = True
                        ?? Min Width = -1,00
                        ?? Min Height = -1,00
                        ?? Preferred Width = -1,00
                        ?? Preferred Height = -1,00
                        ?? Flexible Width = -1,00
                        ?? Flexible Height = -1,00
                        ?? Layout Priority = 1
                     • Component: `TMP_SubMeshUI`
                        ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                        ?? Is Default Material = False
                        ?? Padding = 1,25
                        ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                        ?? Material Reference Index = 1
            ??? **Panel_CityMap** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = False
                  ?? Maskable = True
                  ?? Sprite: `Background` (Sprite)
                  ?? Type = Sliced
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               ??? **Camera_01** [Active] (Layer: UI)
                  • Component: `CameraPoint`
                     ?? Camera Id = "Camera_01"
                     ?? Camera Name = "Камера №1"
                     ?? Snapshot Sprite: `8fb30f6602c76049c23b90c03d305bca_0` (Sprite)
                     ?? Outline Object: `OutlineImage  ` (GameObject)
                     ?? Button: `IconImage     ` (Button)
                  ??? **OutlineImage  ** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **IconImage     ** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `IconImage     ` (Image)
                  ??? **Text** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Камера№1"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 24,00
                        ?? Font Size Base = 24,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = False
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Camera_02** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: `UISprite` (Sprite)
                     ?? Type = Sliced
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
                  • Component: `CameraPoint`
                     ?? Camera Id = "Camera_02"
                     ?? Camera Name = "Камера №2"
                     ?? Snapshot Sprite: `1487837888_0` (Sprite)
                     ?? Outline Object: `OutlineImage  ` (GameObject)
                     ?? Button: `IconImage     ` (Button)
                  ??? **OutlineImage  ** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **IconImage     ** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `IconImage     ` (Image)
                  ??? **Text** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Камера№2"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 24,00
                        ?? Font Size Base = 24,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = False
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Camera_03** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: `UISprite` (Sprite)
                     ?? Type = Sliced
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
                  • Component: `CameraPoint`
                     ?? Camera Id = "Camera_03"
                     ?? Camera Name = "Камера №3"
                     ?? Snapshot Sprite: `images-_5__0` (Sprite)
                     ?? Outline Object: `OutlineImage  ` (GameObject)
                     ?? Button: `IconImage     ` (Button)
                  ??? **OutlineImage  ** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **IconImage     ** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `IconImage     ` (Image)
                  ??? **Text** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Камера№3"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 24,00
                        ?? Font Size Base = 24,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = False
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Camera_04** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: `UISprite` (Sprite)
                     ?? Type = Sliced
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
                  • Component: `CameraPoint`
                     ?? Camera Id = "Camera_04"
                     ?? Camera Name = "Камера №4"
                     ?? Snapshot Sprite: `images-_7__0` (Sprite)
                     ?? Outline Object: `OutlineImage  ` (GameObject)
                     ?? Button: `IconImage     ` (Button)
                  ??? **OutlineImage  ** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **IconImage     ** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `IconImage     ` (Image)
                  ??? **Text** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Камера№4"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 24,00
                        ?? Font Size Base = 24,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = False
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Building_01** [Active] (Layer: UI)
                  • Component: `BuildingTarget`
                     ?? Building Id = "Building_01"
                     ?? Building Name = "Булочная (Кленовая, 20)"
                     ?? Sector Code = "Сектор Б-3"
                     ?? Outline Object: `Outline Object` (GameObject)
                     ?? Button: `BuildingImage` (Button)
                  ??? **Outline Object** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **BuildingImage** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `BuildingImage` (Image)
                  ??? **Text (TMP)** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Булочная"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 22,60
                        ?? Font Size Base = 36,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = True
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Building_02** [Active] (Layer: UI)
                  • Component: `BuildingTarget`
                     ?? Building Id = "Building_02"
                     ?? Building Name = "Двухэтажный дом"
                     ?? Sector Code = "Сектор Д-6"
                     ?? Outline Object: `Outline Object` (GameObject)
                     ?? Button: `BuildingImage` (Button)
                  ??? **Outline Object** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **BuildingImage** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `BuildingImage` (Image)
                  ??? **Text (TMP)** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "2-эт. дом"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 36,00
                        ?? Font Size Base = 36,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = False
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Building_03** [Active] (Layer: UI)
                  • Component: `BuildingTarget`
                     ?? Building Id = "Building_03"
                     ?? Building Name = "Двор с качелями"
                     ?? Sector Code = "Сектор В-1"
                     ?? Outline Object: `Outline Object` (GameObject)
                     ?? Button: `BuildingImage` (Button)
                  ??? **Outline Object** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **BuildingImage** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `BuildingImage` (Image)
                  ??? **Text (TMP)** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Качели"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 30,25
                        ?? Font Size Base = 36,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = True
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
               ??? **Building_04** [Active] (Layer: UI)
                  • Component: `BuildingTarget`
                     ?? Building Id = "Building_04"
                     ?? Building Name = "Дом у окраины"
                     ?? Sector Code = "Сектор А-4"
                     ?? Outline Object: `Outline Object` (GameObject)
                     ?? Button: `BuildingImage` (Button)
                  ??? **Outline Object** [Disabled] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                  ??? **BuildingImage** [Active] (Layer: UI)
                     • Component: `Image`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = True
                        ?? Maskable = True
                        ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Type = Simple
                        ?? Preserve Aspect = False
                        ?? Fill Center = True
                        ?? Fill Method = Radial 360
                        ?? Fill Amount = 1,00
                        ?? Fill Clockwise = True
                        ?? Fill Origin = 0
                        ?? Use Sprite Mesh = False
                        ?? Pixels Per Unit Multiplier = 1,00
                     • Component: `Button`
                        ?? Transition = Color Tint
                        ?? Interactable = True
                        ?? Target Graphic: `BuildingImage` (Image)
                  ??? **Text (TMP)** [Active] (Layer: UI)
                     • Component: `TextMeshProUGUI`
                        ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Raycast Target = False
                        ?? Maskable = True
                        ?? Text = "Окраина"
                        ?? Is Right To Left = False
                        ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                        ?? Shared Material: `LiberationSans SDF Material` (Material)
                        ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Vertex Gradient = False
                        ?? Color Mode = Four Corners Gradient
                        ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Tint All Sprites = False
                        ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Text Style Hash Code = -1183493901
                        ?? Override Html Colors = False
                        ?? Font Size = 24,90
                        ?? Font Size Base = 36,00
                        ?? Font Weight = Regular
                        ?? Enable Auto Sizing = True
                        ?? Font Size Min = 18,00
                        ?? Font Size Max = 72,00
                        ?? Font Style = Normal
                        ?? Horizontal Alignment = Center
                        ?? Vertical Alignment = Middle
                        ?? Text Alignment = Converted
                        ?? Character Spacing = 0,00
                        ?? Character Horizontal Scale = 1,00
                        ?? Word Spacing = 0,00
                        ?? Line Spacing = 0,00
                        ?? Line Spacing Max = 0,00
                        ?? Paragraph Spacing = 0,00
                        ?? Char Width Max Adj = 0,00
                        ?? Text Wrapping Mode = Normal
                        ?? Word Wrapping Ratios = 0,40
                        ?? Overflow Mode = Overflow
                        ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                        ?? Enable Kerning = False
                        ?? Enable Extra Padding = False
                        ?? Check Padding Required = False
                        ?? Is Rich Text = True
                        ?? Emoji Fallback Support = True
                        ?? Parse Ctrl Characters = True
                        ?? Is Orthographic = True
                        ?? Is Culling Enabled = False
                        ?? Horizontal Mapping = Character
                        ?? Vertical Mapping = Character
                        ?? Uv Line Offset = 0,00
                        ?? Geometry Sorting Order = Normal
                        ?? Is Text Object Scale Static = False
                        ?? Vertex Buffer Auto Size Reduction = False
                        ?? Use Max Visible Descender = True
                        ?? Page To Display = 1
                        ?? Is Using Legacy Animation Component = False
                        ?? Is Volumetric Text = False
                        ?? Has Font Asset Changed = False
                        ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ??? **TMP SubMeshUI [LiberationSans SDF Material + LiberationSans SDF Atlas]** [Active] (Layer: UI)
                        • Component: `LayoutElement`
                           ?? Ignore Layout = True
                           ?? Min Width = -1,00
                           ?? Min Height = -1,00
                           ?? Preferred Width = -1,00
                           ?? Preferred Height = -1,00
                           ?? Flexible Width = -1,00
                           ?? Flexible Height = -1,00
                           ?? Layout Priority = 1
                        • Component: `TMP_SubMeshUI`
                           ?? Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Raycast Target = False
                           ?? Maskable = True
                           ?? Font Asset: `LiberationSans SDF - Fallback` (TMP_FontAsset)
                           ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                           ?? Shared Material: `LiberationSans SDF Material + LiberationSans SDF Atlas` (Material)
                           ?? Is Default Material = False
                           ?? Padding = 1,25
                           ?? Text Component: `Text (TMP)` (TextMeshProUGUI)
                           ?? Material Reference Index = 1
            ??? **Image_SnapshotDesc** [Active] (Layer: UI)
               ??? **Image** [Active] (Layer: UI)
                  • Component: `Image`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Type = Simple
                     ?? Preserve Aspect = False
                     ?? Fill Center = True
                     ?? Fill Method = Radial 360
                     ?? Fill Amount = 1,00
                     ?? Fill Clockwise = True
                     ?? Fill Origin = 0
                     ?? Use Sprite Mesh = False
                     ?? Pixels Per Unit Multiplier = 1,00
               ??? **Text_SnapshotDesc** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = False
                     ?? Maskable = True
                     ?? Text = "New Text"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 36,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ??? **Camera Status Image** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Type = Simple
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               ??? **Camera Status Text** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Text = "New Text"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 36,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ??? **Target Building Image** [Active] (Layer: UI)
               • Component: `Image`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Type = Simple
                  ?? Preserve Aspect = False
                  ?? Fill Center = True
                  ?? Fill Method = Radial 360
                  ?? Fill Amount = 1,00
                  ?? Fill Clockwise = True
                  ?? Fill Origin = 0
                  ?? Use Sprite Mesh = False
                  ?? Pixels Per Unit Multiplier = 1,00
               ??? **Target Building Text** [Active] (Layer: UI)
                  • Component: `TextMeshProUGUI`
                     ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Raycast Target = True
                     ?? Maskable = True
                     ?? Text = "New Text"
                     ?? Is Right To Left = False
                     ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                     ?? Shared Material: `LiberationSans SDF Material` (Material)
                     ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Vertex Gradient = False
                     ?? Color Mode = Four Corners Gradient
                     ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Tint All Sprites = False
                     ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Text Style Hash Code = -1183493901
                     ?? Override Html Colors = False
                     ?? Font Size = 72,00
                     ?? Font Size Base = 36,00
                     ?? Font Weight = Regular
                     ?? Enable Auto Sizing = True
                     ?? Font Size Min = 18,00
                     ?? Font Size Max = 72,00
                     ?? Font Style = Normal
                     ?? Horizontal Alignment = Center
                     ?? Vertical Alignment = Middle
                     ?? Text Alignment = Converted
                     ?? Character Spacing = 0,00
                     ?? Character Horizontal Scale = 1,00
                     ?? Word Spacing = 0,00
                     ?? Line Spacing = 0,00
                     ?? Line Spacing Max = 0,00
                     ?? Paragraph Spacing = 0,00
                     ?? Char Width Max Adj = 0,00
                     ?? Text Wrapping Mode = Normal
                     ?? Word Wrapping Ratios = 0,40
                     ?? Overflow Mode = Overflow
                     ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                     ?? Enable Kerning = False
                     ?? Enable Extra Padding = False
                     ?? Check Padding Required = False
                     ?? Is Rich Text = True
                     ?? Emoji Fallback Support = True
                     ?? Parse Ctrl Characters = True
                     ?? Is Orthographic = True
                     ?? Is Culling Enabled = False
                     ?? Horizontal Mapping = Character
                     ?? Vertical Mapping = Character
                     ?? Uv Line Offset = 0,00
                     ?? Geometry Sorting Order = Normal
                     ?? Is Text Object Scale Static = False
                     ?? Vertex Buffer Auto Size Reduction = False
                     ?? Use Max Visible Descender = True
                     ?? Page To Display = 1
                     ?? Is Using Legacy Animation Component = False
                     ?? Is Volumetric Text = False
                     ?? Has Font Asset Changed = False
                     ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
      ??? **Circle** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Circle` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Cube** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cube` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Cylinder** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Cylinder` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Plane** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Plane` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Plane.001** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Plane.001` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Plane.002** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Plane.002` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Plane.003** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Plane.003` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Sphere** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Sphere` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
      ??? **Sphere.001** [Active] (Layer: Default)
         • Component: `MeshFilter`
            ?? Mesh: `Sphere.001` (Mesh)
         • Component: `MeshRenderer`
            ?? Cast Shadows = On
            ?? Receive Shadows = True
            ?? Dynamic Occludee = True
            ?? Static Shadow Caster = False
            ?? Motion Vectors = Per Object Motion
            ?? Light Probe Usage = 1
            ?? Reflection Probe Usage = 1
            ?? Ray Tracing Mode = 2
            ?? Ray Trace Procedural = False
            ?? Ray Tracing Accel Struct Build Flags Override = False
            ?? Ray Tracing Accel Struct Build Flags = 1
            ?? Small Mesh Culling = True
            ?? Force Mesh Lod = -1
            ?? Mesh Lod Selection Bias = 0,00
            ?? Rendering Layer Mask = 1
            ?? Renderer Priority = 0
            ?? Probe Anchor: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Light Probe Volume Override: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Scale In Lightmap = 1,00
            ?? Receive GI = 1
            ?? Preserve U Vs = False
            ?? Ignore Normals For Chart Detection = False
            ?? Important GI = False
            ?? Stitch Lightmap Seams = True
            ?? Minimum Chart Size = 4
            ?? Auto UV Max Distance = 0,50
            ?? Auto UV Max Angle = 89,00
            ?? Lightmap Parameters: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Mask Interaction = None
   ??? **CameraPivot** [Active] (Layer: Default)
      • Component: `RoomViewController`
         ?? Current Index = 1
         ?? Rotation Duration = 0,35
         ?? Is Cyclic = True
      ??? **Main Camera** [Active] (Layer: Default)
         • Component: `Camera`
            ?? Clear Flags = Skybox
            ?? Projection Matrix Mode = 1
            ?? Gate Fit Mode = 2
            ?? FOV Axis Mode = 0
            ?? Iso = 200
            ?? Shutter Speed = 0,01
            ?? Aperture = 16,00
            ?? Focus Distance = 10,00
            ?? Focal Length = 50,00
            ?? Blade Count = 5
            ?? Barrel Clipping = 0,25
            ?? Anamorphism = 0,00
            ?? Near clip plane = 0,30
            ?? Far clip plane = 1000,00
            ?? Field of view = 60,00
            ?? Orthographic = False
            ?? Orthographic size = 5,00
            ?? Depth = -1,00
            ?? Rendering Path = Use Graphics Settings
            ?? Target Texture: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Target Display = 0
            ?? Target Eye = 3
            ?? HDR = True
            ?? Allow MSAA = True
            ?? Allow Dynamic Resolution = False
            ?? Force Into RT = False
            ?? Occlusion Culling = True
            ?? Stereo Convergence = 10,00
            ?? Stereo Separation = 0,02
         • Component: `AudioListener`
         • Component: `UniversalAdditionalCameraData`
            ?? Render Shadows = True
            ?? Requires Depth Texture Option = Use settings from Render Pipeline Asset
            ?? Requires Opaque Texture Option = Use settings from Render Pipeline Asset
            ?? Camera Type = Base
            ?? Renderer Index = -1
            ?? Volume Trigger: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Volume Framework Update Mode Option = Use Pipeline Settings
            ?? Render Post Processing = True
            ?? Antialiasing = No Anti-aliasing
            ?? Antialiasing Quality = High
            ?? Stop Na N = False
            ?? Dithering = False
            ?? Clear Depth = True
            ?? Allow XR Rendering = True
            ?? Allow HDR Output = True
            ?? Use Screen Coord Override = False
            ?? Requires Depth Texture = False
            ?? Requires Color Texture = False
            ?? Version = Depth And Opaque Texture Options
? **Canvas** [Active] (Layer: UI)
   • Component: `Canvas`
      ?? Render Mode = Screen Space - Overlay
      ?? Camera: **[NULL / НЕ НАЗНАЧЕНО]**
      ?? Plane Distance = 100,00
      ?? Pixel Perfect = False
      ?? Receives Events = True
      ?? Override Sorting = False
      ?? Override Pixel Perfect = False
      ?? Sorting Bucket Normalized Size = 0,00
      ?? Vertex Color Always Gamma Space = False
      ?? Additional Shader Channels Flag = -1
      ?? Update Rect Transform For Standalone = Enabled
   • Component: `CanvasScaler`
      ?? Ui Scale Mode = Scale With Screen Size
      ?? Reference Pixels Per Unit = 100,00
      ?? Scale Factor = 1,00
      ?? Screen Match Mode = Match Width Or Height
      ?? Match Width Or Height = 0,50
      ?? Physical Unit = Points
      ?? Fallback Screen DPI = 96,00
      ?? Default Sprite DPI = 96,00
      ?? Dynamic Pixels Per Unit = 1,00
      ?? Preset Info Is World = False
   • Component: `GraphicRaycaster`
      ?? Ignore Reversed Graphics = True
      ?? Blocking Objects = None
   ??? **Dialogue** [Disabled] (Layer: UI)
      • Component: `DialogueUI`
         ?? Root Panel: `Dialogue` (GameObject)
         ?? Speaker Text: `TitleText` (TextMeshProUGUI)
         ?? Body Text: `BodyText` (TextMeshProUGUI)
         ?? Choices Container: `ChoosePanel` (RectTransform)
         ?? Choice Button Prefab: `Button` (Button)
         ?? Chars Per Second = 45,00
         ?? Delay Before Choices = 0,25
      ??? **CallPanel** [Active] (Layer: UI)
         • Component: `Image`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = False
            ?? Maskable = True
            ?? Sprite: `Background` (Sprite)
            ?? Type = Sliced
            ?? Preserve Aspect = False
            ?? Fill Center = True
            ?? Fill Method = Radial 360
            ?? Fill Amount = 1,00
            ?? Fill Clockwise = True
            ?? Fill Origin = 0
            ?? Use Sprite Mesh = False
            ?? Pixels Per Unit Multiplier = 1,00
         ??? **TitleImage** [Active] (Layer: UI)
            • Component: `Image`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Type = Simple
               ?? Preserve Aspect = False
               ?? Fill Center = True
               ?? Fill Method = Radial 360
               ?? Fill Amount = 1,00
               ?? Fill Clockwise = True
               ?? Fill Origin = 0
               ?? Use Sprite Mesh = False
               ?? Pixels Per Unit Multiplier = 1,00
            ??? **TitleText** [Active] (Layer: UI)
               • Component: `TextMeshProUGUI`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Text = "New Text"
                  ?? Is Right To Left = False
                  ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                  ?? Shared Material: `LiberationSans SDF Material` (Material)
                  ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Enable Vertex Gradient = False
                  ?? Color Mode = Four Corners Gradient
                  ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Tint All Sprites = False
                  ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Text Style Hash Code = -1183493901
                  ?? Override Html Colors = False
                  ?? Font Size = 100,00
                  ?? Font Size Base = 44,30
                  ?? Font Weight = Regular
                  ?? Enable Auto Sizing = True
                  ?? Font Size Min = 18,00
                  ?? Font Size Max = 100,00
                  ?? Font Style = Normal
                  ?? Horizontal Alignment = Center
                  ?? Vertical Alignment = Middle
                  ?? Text Alignment = Converted
                  ?? Character Spacing = 0,00
                  ?? Character Horizontal Scale = 1,00
                  ?? Word Spacing = 0,00
                  ?? Line Spacing = 0,00
                  ?? Line Spacing Max = 0,00
                  ?? Paragraph Spacing = 0,00
                  ?? Char Width Max Adj = 0,00
                  ?? Text Wrapping Mode = Normal
                  ?? Word Wrapping Ratios = 0,40
                  ?? Overflow Mode = Overflow
                  ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Enable Kerning = False
                  ?? Enable Extra Padding = False
                  ?? Check Padding Required = False
                  ?? Is Rich Text = True
                  ?? Emoji Fallback Support = True
                  ?? Parse Ctrl Characters = True
                  ?? Is Orthographic = True
                  ?? Is Culling Enabled = False
                  ?? Horizontal Mapping = Character
                  ?? Vertical Mapping = Character
                  ?? Uv Line Offset = 0,00
                  ?? Geometry Sorting Order = Normal
                  ?? Is Text Object Scale Static = False
                  ?? Vertex Buffer Auto Size Reduction = False
                  ?? Use Max Visible Descender = True
                  ?? Page To Display = 1
                  ?? Is Using Legacy Animation Component = False
                  ?? Is Volumetric Text = False
                  ?? Has Font Asset Changed = False
                  ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
         ??? **BodyImage** [Active] (Layer: UI)
            • Component: `Image`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Type = Simple
               ?? Preserve Aspect = False
               ?? Fill Center = True
               ?? Fill Method = Radial 360
               ?? Fill Amount = 1,00
               ?? Fill Clockwise = True
               ?? Fill Origin = 0
               ?? Use Sprite Mesh = False
               ?? Pixels Per Unit Multiplier = 1,00
            ??? **BodyText** [Active] (Layer: UI)
               • Component: `TextMeshProUGUI`
                  ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Raycast Target = True
                  ?? Maskable = True
                  ?? Text = "New Text"
                  ?? Is Right To Left = False
                  ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
                  ?? Shared Material: `LiberationSans SDF Material` (Material)
                  ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Enable Vertex Gradient = False
                  ?? Color Mode = Four Corners Gradient
                  ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Tint All Sprites = False
                  ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Text Style Hash Code = -1183493901
                  ?? Override Html Colors = False
                  ?? Font Size = 100,00
                  ?? Font Size Base = 44,30
                  ?? Font Weight = Regular
                  ?? Enable Auto Sizing = True
                  ?? Font Size Min = 18,00
                  ?? Font Size Max = 100,00
                  ?? Font Style = Normal
                  ?? Horizontal Alignment = Center
                  ?? Vertical Alignment = Middle
                  ?? Text Alignment = Converted
                  ?? Character Spacing = 0,00
                  ?? Character Horizontal Scale = 1,00
                  ?? Word Spacing = 0,00
                  ?? Line Spacing = 0,00
                  ?? Line Spacing Max = 0,00
                  ?? Paragraph Spacing = 0,00
                  ?? Char Width Max Adj = 0,00
                  ?? Text Wrapping Mode = Normal
                  ?? Word Wrapping Ratios = 0,40
                  ?? Overflow Mode = Overflow
                  ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
                  ?? Enable Kerning = False
                  ?? Enable Extra Padding = False
                  ?? Check Padding Required = False
                  ?? Is Rich Text = True
                  ?? Emoji Fallback Support = True
                  ?? Parse Ctrl Characters = True
                  ?? Is Orthographic = True
                  ?? Is Culling Enabled = False
                  ?? Horizontal Mapping = Character
                  ?? Vertical Mapping = Character
                  ?? Uv Line Offset = 0,00
                  ?? Geometry Sorting Order = Normal
                  ?? Is Text Object Scale Static = False
                  ?? Vertex Buffer Auto Size Reduction = False
                  ?? Use Max Visible Descender = True
                  ?? Page To Display = 1
                  ?? Is Using Legacy Animation Component = False
                  ?? Is Volumetric Text = False
                  ?? Has Font Asset Changed = False
                  ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
         ??? **ChoosePanel** [Active] (Layer: UI)
            • Component: `Image`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Type = Sliced
               ?? Preserve Aspect = False
               ?? Fill Center = True
               ?? Fill Method = Radial 360
               ?? Fill Amount = 1,00
               ?? Fill Clockwise = True
               ?? Fill Origin = 0
               ?? Use Sprite Mesh = False
               ?? Pixels Per Unit Multiplier = 1,00
            • Component: `VerticalLayoutGroup`
               ?? Child Alignment = Middle Center
               ?? Spacing = 15,00
               ?? Child Force Expand Width = True
               ?? Child Force Expand Height = True
               ?? Child Control Width = True
               ?? Child Control Height = True
               ?? Child Scale Width = False
               ?? Child Scale Height = False
               ?? Reverse Arrangement = False
            • Component: `ContentSizeFitter`
               ?? Horizontal Fit = Unconstrained
               ?? Vertical Fit = Unconstrained
   ??? **RotateLeftButton** [Disabled] (Layer: UI)
      • Component: `Image`
         ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Raycast Target = True
         ?? Maskable = True
         ?? Sprite: `UISprite` (Sprite)
         ?? Type = Sliced
         ?? Preserve Aspect = False
         ?? Fill Center = True
         ?? Fill Method = Radial 360
         ?? Fill Amount = 1,00
         ?? Fill Clockwise = True
         ?? Fill Origin = 0
         ?? Use Sprite Mesh = False
         ?? Pixels Per Unit Multiplier = 1,00
      • Component: `Button`
         ?? Transition = Color Tint
         ?? Interactable = True
         ?? Target Graphic: `RotateLeftButton` (Image)
      ??? **Text (TMP)** [Active] (Layer: UI)
         • Component: `TextMeshProUGUI`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = True
            ?? Maskable = True
            ?? Text = "Left"
            ?? Is Right To Left = False
            ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
            ?? Shared Material: `LiberationSans SDF Material` (Material)
            ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Vertex Gradient = False
            ?? Color Mode = Four Corners Gradient
            ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Tint All Sprites = False
            ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Text Style Hash Code = -1183493901
            ?? Override Html Colors = False
            ?? Font Size = 50,00
            ?? Font Size Base = 50,00
            ?? Font Weight = Regular
            ?? Enable Auto Sizing = False
            ?? Font Size Min = 0,00
            ?? Font Size Max = 0,00
            ?? Font Style = Normal
            ?? Horizontal Alignment = Center
            ?? Vertical Alignment = Middle
            ?? Text Alignment = Converted
            ?? Character Spacing = 0,00
            ?? Character Horizontal Scale = 1,00
            ?? Word Spacing = 0,00
            ?? Line Spacing = 0,00
            ?? Line Spacing Max = 0,00
            ?? Paragraph Spacing = 0,00
            ?? Char Width Max Adj = 0,00
            ?? Text Wrapping Mode = No Wrap
            ?? Word Wrapping Ratios = 0,40
            ?? Overflow Mode = Overflow
            ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Kerning = False
            ?? Enable Extra Padding = False
            ?? Check Padding Required = False
            ?? Is Rich Text = True
            ?? Emoji Fallback Support = True
            ?? Parse Ctrl Characters = True
            ?? Is Orthographic = True
            ?? Is Culling Enabled = False
            ?? Horizontal Mapping = Character
            ?? Vertical Mapping = Character
            ?? Uv Line Offset = 0,00
            ?? Geometry Sorting Order = Normal
            ?? Is Text Object Scale Static = False
            ?? Vertex Buffer Auto Size Reduction = False
            ?? Use Max Visible Descender = True
            ?? Page To Display = 1
            ?? Is Using Legacy Animation Component = False
            ?? Is Volumetric Text = False
            ?? Has Font Asset Changed = False
            ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
   ??? **RotateRightButton** [Disabled] (Layer: UI)
      • Component: `Image`
         ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Raycast Target = True
         ?? Maskable = True
         ?? Sprite: `UISprite` (Sprite)
         ?? Type = Sliced
         ?? Preserve Aspect = False
         ?? Fill Center = True
         ?? Fill Method = Radial 360
         ?? Fill Amount = 1,00
         ?? Fill Clockwise = True
         ?? Fill Origin = 0
         ?? Use Sprite Mesh = False
         ?? Pixels Per Unit Multiplier = 1,00
      • Component: `Button`
         ?? Transition = Color Tint
         ?? Interactable = True
         ?? Target Graphic: `RotateRightButton` (Image)
      ??? **Text (TMP)** [Active] (Layer: UI)
         • Component: `TextMeshProUGUI`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = True
            ?? Maskable = True
            ?? Text = "Right"
            ?? Is Right To Left = False
            ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
            ?? Shared Material: `LiberationSans SDF Material` (Material)
            ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Vertex Gradient = False
            ?? Color Mode = Four Corners Gradient
            ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Tint All Sprites = False
            ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Text Style Hash Code = -1183493901
            ?? Override Html Colors = False
            ?? Font Size = 50,00
            ?? Font Size Base = 50,00
            ?? Font Weight = Regular
            ?? Enable Auto Sizing = False
            ?? Font Size Min = 0,00
            ?? Font Size Max = 0,00
            ?? Font Style = Normal
            ?? Horizontal Alignment = Center
            ?? Vertical Alignment = Middle
            ?? Text Alignment = Converted
            ?? Character Spacing = 0,00
            ?? Character Horizontal Scale = 1,00
            ?? Word Spacing = 0,00
            ?? Line Spacing = 0,00
            ?? Line Spacing Max = 0,00
            ?? Paragraph Spacing = 0,00
            ?? Char Width Max Adj = 0,00
            ?? Text Wrapping Mode = No Wrap
            ?? Word Wrapping Ratios = 0,40
            ?? Overflow Mode = Overflow
            ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Kerning = False
            ?? Enable Extra Padding = False
            ?? Check Padding Required = False
            ?? Is Rich Text = True
            ?? Emoji Fallback Support = True
            ?? Parse Ctrl Characters = True
            ?? Is Orthographic = True
            ?? Is Culling Enabled = False
            ?? Horizontal Mapping = Character
            ?? Vertical Mapping = Character
            ?? Uv Line Offset = 0,00
            ?? Geometry Sorting Order = Normal
            ?? Is Text Object Scale Static = False
            ?? Vertex Buffer Auto Size Reduction = False
            ?? Use Max Visible Descender = True
            ?? Page To Display = 1
            ?? Is Using Legacy Animation Component = False
            ?? Is Volumetric Text = False
            ?? Has Font Asset Changed = False
            ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
   ??? **PulseMonitorHUD** [Disabled] (Layer: UI)
      • Component: `Image`
         ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Raycast Target = True
         ?? Maskable = True
         ?? Sprite: `Background` (Sprite)
         ?? Type = Sliced
         ?? Preserve Aspect = False
         ?? Fill Center = True
         ?? Fill Method = Radial 360
         ?? Fill Amount = 1,00
         ?? Fill Clockwise = True
         ?? Fill Origin = 0
         ?? Use Sprite Mesh = False
         ?? Pixels Per Unit Multiplier = 1,00
      • Component: `SanityPulseHUD`
         ?? Shift Controller: `GameShiftController` (GameShiftController)
         ?? Hud Root: `PulseMonitorHUD` (RectTransform)
         ?? Heart Icon Rect: `Icon_Heart` (RectTransform)
         ?? Heart Icon Graphic: `Icon_Heart` (Image)
         ?? Ecg Line: `ECG_Line` (ECGLineGraphic)
         ?? Bpm Text: `Text_BPM` (TextMeshProUGUI)
         ?? State Label Text: `Text_StressState` (TextMeshProUGUI)
         ?? Sanity Percent Text: `Text_SanityPercent` (TextMeshProUGUI)
         ?? High Sanity Threshold = 70,00
         ?? Low Sanity Threshold = 35,00
         ?? Calm Bpm Min = 60,00
         ?? Calm Bpm Max = 70,00
         ?? Tense Bpm Min = 85,00
         ?? Tense Bpm Max = 110,00
         ?? Panic Bpm Min = 130,00
         ?? Panic Bpm Max = 165,00
         ?? Icon Base Scale = 1,00
         ?? Icon Beat Peak Scale = 1,24
         ?? Panic Shake Amplitude = 2,50
         ?? Value Smooth Speed = 4,00
      ??? **Image** [Active] (Layer: UI)
         • Component: `Image`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = True
            ?? Maskable = True
            ?? Sprite: `Новый проект (11)_0` (Sprite)
            ?? Type = Simple
            ?? Preserve Aspect = False
            ?? Fill Center = True
            ?? Fill Method = Radial 360
            ?? Fill Amount = 1,00
            ?? Fill Clockwise = True
            ?? Fill Origin = 0
            ?? Use Sprite Mesh = False
            ?? Pixels Per Unit Multiplier = 1,00
         ??? **Icon_Heart** [Active] (Layer: UI)
            • Component: `Image`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Sprite: `free-icon-heart-2107845 (1)_0` (Sprite)
               ?? Type = Simple
               ?? Preserve Aspect = False
               ?? Fill Center = True
               ?? Fill Method = Radial 360
               ?? Fill Amount = 1,00
               ?? Fill Clockwise = True
               ?? Fill Origin = 0
               ?? Use Sprite Mesh = False
               ?? Pixels Per Unit Multiplier = 1,00
      ??? **ECG_Line** [Active] (Layer: UI)
         • Component: `ECGLineGraphic`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = False
            ?? Maskable = True
            ?? Sample Count = 72
            ?? Line Thickness = 3,00
            ?? Cycles Visible = 2,00
            ?? Tail Min Alpha = 0,15
      ??? **Text_BPM** [Active] (Layer: UI)
         • Component: `TextMeshProUGUI`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = False
            ?? Maskable = True
            ?? Text = "65 BPM"
            ?? Is Right To Left = False
            ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
            ?? Shared Material: `LiberationSans SDF Material` (Material)
            ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Vertex Gradient = False
            ?? Color Mode = Four Corners Gradient
            ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Tint All Sprites = False
            ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Text Style Hash Code = -1183493901
            ?? Override Html Colors = False
            ?? Font Size = 24,80
            ?? Font Size Base = 36,00
            ?? Font Weight = Regular
            ?? Enable Auto Sizing = True
            ?? Font Size Min = 18,00
            ?? Font Size Max = 72,00
            ?? Font Style = Normal
            ?? Horizontal Alignment = Center
            ?? Vertical Alignment = Middle
            ?? Text Alignment = Converted
            ?? Character Spacing = 0,00
            ?? Character Horizontal Scale = 1,00
            ?? Word Spacing = 0,00
            ?? Line Spacing = 0,00
            ?? Line Spacing Max = 0,00
            ?? Paragraph Spacing = 0,00
            ?? Char Width Max Adj = 0,00
            ?? Text Wrapping Mode = Normal
            ?? Word Wrapping Ratios = 0,40
            ?? Overflow Mode = Overflow
            ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Kerning = False
            ?? Enable Extra Padding = False
            ?? Check Padding Required = False
            ?? Is Rich Text = True
            ?? Emoji Fallback Support = True
            ?? Parse Ctrl Characters = True
            ?? Is Orthographic = True
            ?? Is Culling Enabled = False
            ?? Horizontal Mapping = Character
            ?? Vertical Mapping = Character
            ?? Uv Line Offset = 0,00
            ?? Geometry Sorting Order = Normal
            ?? Is Text Object Scale Static = False
            ?? Vertex Buffer Auto Size Reduction = False
            ?? Use Max Visible Descender = True
            ?? Page To Display = 1
            ?? Is Using Legacy Animation Component = False
            ?? Is Volumetric Text = False
            ?? Has Font Asset Changed = False
            ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
      ??? **Text_StressState** [Active] (Layer: UI)
         • Component: `TextMeshProUGUI`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = False
            ?? Maskable = True
            ?? Text = "НОРМА"
            ?? Is Right To Left = False
            ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
            ?? Shared Material: `LiberationSans SDF Material` (Material)
            ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Vertex Gradient = False
            ?? Color Mode = Four Corners Gradient
            ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Tint All Sprites = False
            ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Text Style Hash Code = -1183493901
            ?? Override Html Colors = False
            ?? Font Size = 24,80
            ?? Font Size Base = 36,00
            ?? Font Weight = Regular
            ?? Enable Auto Sizing = True
            ?? Font Size Min = 18,00
            ?? Font Size Max = 72,00
            ?? Font Style = Normal
            ?? Horizontal Alignment = Center
            ?? Vertical Alignment = Middle
            ?? Text Alignment = Converted
            ?? Character Spacing = 0,00
            ?? Character Horizontal Scale = 1,00
            ?? Word Spacing = 0,00
            ?? Line Spacing = 0,00
            ?? Line Spacing Max = 0,00
            ?? Paragraph Spacing = 0,00
            ?? Char Width Max Adj = 0,00
            ?? Text Wrapping Mode = Normal
            ?? Word Wrapping Ratios = 0,40
            ?? Overflow Mode = Overflow
            ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Kerning = False
            ?? Enable Extra Padding = False
            ?? Check Padding Required = False
            ?? Is Rich Text = True
            ?? Emoji Fallback Support = True
            ?? Parse Ctrl Characters = True
            ?? Is Orthographic = True
            ?? Is Culling Enabled = False
            ?? Horizontal Mapping = Character
            ?? Vertical Mapping = Character
            ?? Uv Line Offset = 0,00
            ?? Geometry Sorting Order = Normal
            ?? Is Text Object Scale Static = False
            ?? Vertex Buffer Auto Size Reduction = False
            ?? Use Max Visible Descender = True
            ?? Page To Display = 1
            ?? Is Using Legacy Animation Component = False
            ?? Is Volumetric Text = False
            ?? Has Font Asset Changed = False
            ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
      ??? **Text_SanityPercent** [Active] (Layer: UI)
         • Component: `TextMeshProUGUI`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = False
            ?? Maskable = True
            ?? Text = "80%"
            ?? Is Right To Left = False
            ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
            ?? Shared Material: `LiberationSans SDF Material` (Material)
            ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Vertex Gradient = False
            ?? Color Mode = Four Corners Gradient
            ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Tint All Sprites = False
            ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Text Style Hash Code = -1183493901
            ?? Override Html Colors = False
            ?? Font Size = 24,80
            ?? Font Size Base = 36,00
            ?? Font Weight = Regular
            ?? Enable Auto Sizing = True
            ?? Font Size Min = 18,00
            ?? Font Size Max = 72,00
            ?? Font Style = Normal
            ?? Horizontal Alignment = Center
            ?? Vertical Alignment = Middle
            ?? Text Alignment = Converted
            ?? Character Spacing = 0,00
            ?? Character Horizontal Scale = 1,00
            ?? Word Spacing = 0,00
            ?? Line Spacing = 0,00
            ?? Line Spacing Max = 0,00
            ?? Paragraph Spacing = 0,00
            ?? Char Width Max Adj = 0,00
            ?? Text Wrapping Mode = Normal
            ?? Word Wrapping Ratios = 0,40
            ?? Overflow Mode = Overflow
            ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Enable Kerning = False
            ?? Enable Extra Padding = False
            ?? Check Padding Required = False
            ?? Is Rich Text = True
            ?? Emoji Fallback Support = True
            ?? Parse Ctrl Characters = True
            ?? Is Orthographic = True
            ?? Is Culling Enabled = False
            ?? Horizontal Mapping = Character
            ?? Vertical Mapping = Character
            ?? Uv Line Offset = 0,00
            ?? Geometry Sorting Order = Normal
            ?? Is Text Object Scale Static = False
            ?? Vertex Buffer Auto Size Reduction = False
            ?? Use Max Visible Descender = True
            ?? Page To Display = 1
            ?? Is Using Legacy Animation Component = False
            ?? Is Volumetric Text = False
            ?? Has Font Asset Changed = False
            ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
   ??? **Panel_ShiftEnd** [Disabled] (Layer: UI)
      • Component: `Image`
         ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Raycast Target = True
         ?? Maskable = True
         ?? Sprite: `Background` (Sprite)
         ?? Type = Sliced
         ?? Preserve Aspect = False
         ?? Fill Center = True
         ?? Fill Method = Radial 360
         ?? Fill Amount = 1,00
         ?? Fill Clockwise = True
         ?? Fill Origin = 0
         ?? Use Sprite Mesh = False
         ?? Pixels Per Unit Multiplier = 1,00
      ??? **Image_EndTitle** [Active] (Layer: UI)
         • Component: `Image`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = True
            ?? Maskable = True
            ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Type = Simple
            ?? Preserve Aspect = False
            ?? Fill Center = True
            ?? Fill Method = Radial 360
            ?? Fill Amount = 1,00
            ?? Fill Clockwise = True
            ?? Fill Origin = 0
            ?? Use Sprite Mesh = False
            ?? Pixels Per Unit Multiplier = 1,00
         ??? **Text_EndTitle** [Active] (Layer: UI)
            • Component: `TextMeshProUGUI`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Text = "New Text"
               ?? Is Right To Left = False
               ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
               ?? Shared Material: `LiberationSans SDF Material` (Material)
               ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Enable Vertex Gradient = False
               ?? Color Mode = Four Corners Gradient
               ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Tint All Sprites = False
               ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Text Style Hash Code = -1183493901
               ?? Override Html Colors = False
               ?? Font Size = 72,00
               ?? Font Size Base = 36,00
               ?? Font Weight = Regular
               ?? Enable Auto Sizing = True
               ?? Font Size Min = 18,00
               ?? Font Size Max = 72,00
               ?? Font Style = Normal
               ?? Horizontal Alignment = Center
               ?? Vertical Alignment = Middle
               ?? Text Alignment = Converted
               ?? Character Spacing = 0,00
               ?? Character Horizontal Scale = 1,00
               ?? Word Spacing = 0,00
               ?? Line Spacing = 0,00
               ?? Line Spacing Max = 0,00
               ?? Paragraph Spacing = 0,00
               ?? Char Width Max Adj = 0,00
               ?? Text Wrapping Mode = Normal
               ?? Word Wrapping Ratios = 0,40
               ?? Overflow Mode = Overflow
               ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Enable Kerning = False
               ?? Enable Extra Padding = False
               ?? Check Padding Required = False
               ?? Is Rich Text = True
               ?? Emoji Fallback Support = True
               ?? Parse Ctrl Characters = True
               ?? Is Orthographic = True
               ?? Is Culling Enabled = False
               ?? Horizontal Mapping = Character
               ?? Vertical Mapping = Character
               ?? Uv Line Offset = 0,00
               ?? Geometry Sorting Order = Normal
               ?? Is Text Object Scale Static = False
               ?? Vertex Buffer Auto Size Reduction = False
               ?? Use Max Visible Descender = True
               ?? Page To Display = 1
               ?? Is Using Legacy Animation Component = False
               ?? Is Volumetric Text = False
               ?? Has Font Asset Changed = False
               ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
      ??? **Image_EndSummary** [Active] (Layer: UI)
         • Component: `Image`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = True
            ?? Maskable = True
            ?? Sprite: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Type = Simple
            ?? Preserve Aspect = False
            ?? Fill Center = True
            ?? Fill Method = Radial 360
            ?? Fill Amount = 1,00
            ?? Fill Clockwise = True
            ?? Fill Origin = 0
            ?? Use Sprite Mesh = False
            ?? Pixels Per Unit Multiplier = 1,00
         ??? **Text_EndSummary** [Active] (Layer: UI)
            • Component: `TextMeshProUGUI`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Text = "New Text"
               ?? Is Right To Left = False
               ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
               ?? Shared Material: `LiberationSans SDF Material` (Material)
               ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Enable Vertex Gradient = False
               ?? Color Mode = Four Corners Gradient
               ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Tint All Sprites = False
               ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Text Style Hash Code = -1183493901
               ?? Override Html Colors = False
               ?? Font Size = 72,00
               ?? Font Size Base = 36,00
               ?? Font Weight = Regular
               ?? Enable Auto Sizing = True
               ?? Font Size Min = 18,00
               ?? Font Size Max = 72,00
               ?? Font Style = Normal
               ?? Horizontal Alignment = Center
               ?? Vertical Alignment = Middle
               ?? Text Alignment = Converted
               ?? Character Spacing = 0,00
               ?? Character Horizontal Scale = 1,00
               ?? Word Spacing = 0,00
               ?? Line Spacing = 0,00
               ?? Line Spacing Max = 0,00
               ?? Paragraph Spacing = 0,00
               ?? Char Width Max Adj = 0,00
               ?? Text Wrapping Mode = Normal
               ?? Word Wrapping Ratios = 0,40
               ?? Overflow Mode = Overflow
               ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Enable Kerning = False
               ?? Enable Extra Padding = False
               ?? Check Padding Required = False
               ?? Is Rich Text = True
               ?? Emoji Fallback Support = True
               ?? Parse Ctrl Characters = True
               ?? Is Orthographic = True
               ?? Is Culling Enabled = False
               ?? Horizontal Mapping = Character
               ?? Vertical Mapping = Character
               ?? Uv Line Offset = 0,00
               ?? Geometry Sorting Order = Normal
               ?? Is Text Object Scale Static = False
               ?? Vertex Buffer Auto Size Reduction = False
               ?? Use Max Visible Descender = True
               ?? Page To Display = 1
               ?? Is Using Legacy Animation Component = False
               ?? Is Volumetric Text = False
               ?? Has Font Asset Changed = False
               ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
      ??? **Btn_Restart** [Active] (Layer: UI)
         • Component: `Image`
            ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
            ?? Raycast Target = True
            ?? Maskable = True
            ?? Sprite: `UISprite` (Sprite)
            ?? Type = Sliced
            ?? Preserve Aspect = False
            ?? Fill Center = True
            ?? Fill Method = Radial 360
            ?? Fill Amount = 1,00
            ?? Fill Clockwise = True
            ?? Fill Origin = 0
            ?? Use Sprite Mesh = False
            ?? Pixels Per Unit Multiplier = 1,00
         • Component: `Button`
            ?? Transition = Color Tint
            ?? Interactable = True
            ?? Target Graphic: `Btn_Restart` (Image)
         ??? **Text (TMP)** [Active] (Layer: UI)
            • Component: `TextMeshProUGUI`
               ?? Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Raycast Target = True
               ?? Maskable = True
               ?? Text = "Начать сначала"
               ?? Is Right To Left = False
               ?? Font Asset: `LiberationSans SDF` (TMP_FontAsset)
               ?? Shared Material: `LiberationSans SDF Material` (Material)
               ?? Font Material: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Enable Vertex Gradient = False
               ?? Color Mode = Four Corners Gradient
               ?? Font Color Gradient Preset: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Sprite Asset: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Tint All Sprites = False
               ?? Style Sheet: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Text Style Hash Code = -1183493901
               ?? Override Html Colors = False
               ?? Font Size = 72,00
               ?? Font Size Base = 24,00
               ?? Font Weight = Regular
               ?? Enable Auto Sizing = True
               ?? Font Size Min = 18,00
               ?? Font Size Max = 72,00
               ?? Font Style = Normal
               ?? Horizontal Alignment = Center
               ?? Vertical Alignment = Middle
               ?? Text Alignment = Converted
               ?? Character Spacing = 0,00
               ?? Character Horizontal Scale = 1,00
               ?? Word Spacing = 0,00
               ?? Line Spacing = 0,00
               ?? Line Spacing Max = 0,00
               ?? Paragraph Spacing = 0,00
               ?? Char Width Max Adj = 0,00
               ?? Text Wrapping Mode = Normal
               ?? Word Wrapping Ratios = 0,40
               ?? Overflow Mode = Overflow
               ?? Linked Text Component: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Parent Linked Component: **[NULL / НЕ НАЗНАЧЕНО]**
               ?? Enable Kerning = False
               ?? Enable Extra Padding = False
               ?? Check Padding Required = False
               ?? Is Rich Text = True
               ?? Emoji Fallback Support = True
               ?? Parse Ctrl Characters = True
               ?? Is Orthographic = True
               ?? Is Culling Enabled = False
               ?? Horizontal Mapping = Character
               ?? Vertical Mapping = Character
               ?? Uv Line Offset = 0,00
               ?? Geometry Sorting Order = Normal
               ?? Is Text Object Scale Static = False
               ?? Vertex Buffer Auto Size Reduction = False
               ?? Use Max Visible Descender = True
               ?? Page To Display = 1
               ?? Is Using Legacy Animation Component = False
               ?? Is Volumetric Text = False
               ?? Has Font Asset Changed = False
               ?? Base Material: **[NULL / НЕ НАЗНАЧЕНО]**
? **EventSystem** [Active] (Layer: Default)
   • Component: `EventSystem`
      ?? First Selected: **[NULL / НЕ НАЗНАЧЕНО]**
      ?? Send Navigation Events = True
      ?? Drag Threshold = 10
   • Component: `InputSystemUIInputModule`
      ?? Send Pointer Hover To Parent = True
      ?? Move Repeat Delay = 0,50
      ?? Move Repeat Rate = 0,10
      ?? XR Tracking Origin: **[NULL / НЕ НАЗНАЧЕНО]**
      ?? Deselect On Background Click = True
      ?? Pointer Behavior = Single Mouse Or Pen But Multi Touch And Track
      ?? Scroll Delta Per Tick = 6,00
? **GameShiftController** [Active] (Layer: Default)
   • Component: `GameShiftController`
      ?? Shift Config: `ShiftConfig` (ShiftConfig)
      ?? Left Monitor: `Canvas_LeftMonitor` (LeftMonitorShopController)
      ?? Right Monitor: `Canvas_RightMonitor` (RightMonitorMapController)
      ?? Dialogue UI: `Dialogue` (DialogueUI)
      ?? End Screen Panel: `Panel_ShiftEnd` (GameObject)
      ?? End Title Text: `Text_EndTitle` (TextMeshProUGUI)
      ?? End Summary Text: `Text_EndSummary` (TextMeshProUGUI)
      ?? Restart Button: `Btn_Restart` (Button)
      ?? Panic Before Game Over Seconds = 3,50
? **SanityEffectsController** [Active] (Layer: Default)
   • Component: `SanityEffectsController`
      ?? Shift Controller: `GameShiftController` (GameShiftController)
      ?? Global Volume: `Global Volume` (Volume)
      ?? Min Vignette = 0,18
      ?? Max Vignette = 0,58
      ?? Min Film Grain = 0,08
      ?? Max Film Grain = 0,85
      ?? Min Chromatic Aberration = 0,00
      ?? Max Chromatic Aberration = 0,70
      ?? Effect Smooth Speed = 3,00
      ?? Desk Lamp Light: `Point Light 1` (Light)
      ?? Flicker Condition Threshold = 40,00
      ?? Min Pause Between Flickers = 1,50
      ?? Max Pause Between Flickers = 6,00
      ?? Heartbeat Audio: `Heartbeat Audio` (AudioSource)
      ?? Heartbeat Start Threshold = 75,00
      ?? Heartbeat Max Volume = 0,75
      ?? Whisper Audio: `Whisper Audio` (AudioSource)
      ?? Whisper Start Threshold = 55,00
      ?? Whisper Max Volume = 0,60
? **SoundManager** [Active] (Layer: Default)
   ??? **Heartbeat Audio** [Active] (Layer: Default)
      • Component: `AudioSource`
         ?? Output Audio Mixer Group: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Audio Clip: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Resource: `universfield-heartbeat-single-383748` (AudioClip)
         ?? Play On Awake = True
         ?? Volume = 1,00
         ?? Pitch = 1,00
         ?? Loop = True
         ?? Mute = False
         ?? Spatialize = False
         ?? Spatialize Post Effects = False
         ?? Priority = 128
         ?? Doppler Level = 1,00
         ?? Min Distance = 1,00
         ?? Max Distance = 500,00
         ?? Pan 2D = 0,00
         ?? Rolloff Mode = Logarithmic Rolloff
         ?? Bypass Effects = False
         ?? Bypass Listener Effects = False
         ?? Bypass Reverb Zones = False
   ??? **Whisper Audio** [Active] (Layer: Default)
      • Component: `AudioSource`
         ?? Output Audio Mixer Group: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Audio Clip: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Resource: `freesound_community-creaky-door-52038` (AudioClip)
         ?? Play On Awake = False
         ?? Volume = 0,69
         ?? Pitch = 1,00
         ?? Loop = True
         ?? Mute = False
         ?? Spatialize = False
         ?? Spatialize Post Effects = False
         ?? Priority = 128
         ?? Doppler Level = 1,00
         ?? Min Distance = 1,00
         ?? Max Distance = 500,00
         ?? Pan 2D = 0,00
         ?? Rolloff Mode = Logarithmic Rolloff
         ?? Bypass Effects = False
         ?? Bypass Listener Effects = False
         ?? Bypass Reverb Zones = False
   ??? **UISoundPlayer** [Active] (Layer: Default)
      • Component: `UISoundPlayer`
         ?? Sfx Source: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Click Clip: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Shutter Clip: **[NULL / НЕ НАЗНАЧЕНО]**
         ?? Radio Clip: **[NULL / НЕ НАЗНАЧЕНО]**

======================================================================
## 4. СВОДКА ДИАГНОСТИКИ
• Экспортировано C# скриптов: 20
• Экспортировано ScriptableObject конфигов: 20
• Всего объектов на сцене: 159
• Ошибок Missing Script: 0
• Пустых ссылок [NULL]: 476
======================================================================
