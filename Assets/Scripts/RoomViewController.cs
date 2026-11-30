using System.Collections;
using UnityEngine;

public class RoomViewController : MonoBehaviour
{
    [Header("Поворот по горизонтали (Влево / Вправо — A / D)")]
    [Tooltip("Углы по оси Y: -45 (левый ТВ), 0 (центр), 45 (правый ТВ), 180 (дверь)")]
    [SerializeField] private float[] _targetYawAngles = new float[] { -45f, 0f, 45f, 180f };
    [SerializeField] private int _currentIndex = 1; // Индекс по умолчанию (0 градусов)
    [SerializeField] private bool _isCyclic = true;

    [Header("Наклон по вертикали (Вверх / Вниз — W / S)")]
    [Tooltip("Углы по оси X: -30 (потолок), 0 (мониторы прямо), 25 (стол)")]
    [SerializeField] private float[] _targetPitchAngles = new float[] { -30f, 0f, 25f };
    [SerializeField] private int _currentPitchIndex = 1; // Индекс по умолчанию: 0 градусов (прямо)

    [Header("Параметры анимации")]
    [SerializeField] private float _rotationDuration = 0.35f;
    [SerializeField] private AnimationCurve _smoothCurve = AnimationCurve.EaseInOut(0, 0, 1, 1);

    private Coroutine _rotationCoroutine;

    private void Start()
    {
        // Начальная установка углов поворота
        if (_targetYawAngles != null && _targetYawAngles.Length > 0)
        {
            _currentIndex = Mathf.Clamp(_currentIndex, 0, _targetYawAngles.Length - 1);
        }

        if (_targetPitchAngles != null && _targetPitchAngles.Length > 0)
        {
            _currentPitchIndex = Mathf.Clamp(_currentPitchIndex, 0, _targetPitchAngles.Length - 1);
        }

        ApplyInstantRotation();
    }

    private void Update()
    {
#if ENABLE_INPUT_SYSTEM
        var kb = UnityEngine.InputSystem.Keyboard.current;
        if (kb != null)
        {
            // Горизонтальный поворот (A / D и стрелки)
            if (kb.aKey.wasPressedThisFrame || kb.leftArrowKey.wasPressedThisFrame) RotateLeft();
            if (kb.dKey.wasPressedThisFrame || kb.rightArrowKey.wasPressedThisFrame) RotateRight();

            // Вертикальный наклон (W / S и стрелки)
            if (kb.wKey.wasPressedThisFrame || kb.upArrowKey.wasPressedThisFrame) RotateUp();
            if (kb.sKey.wasPressedThisFrame || kb.downArrowKey.wasPressedThisFrame) RotateDown();
        }
#else
        if (Input.GetKeyDown(KeyCode.A) || Input.GetKeyDown(KeyCode.LeftArrow)) RotateLeft();
        if (Input.GetKeyDown(KeyCode.D) || Input.GetKeyDown(KeyCode.RightArrow)) RotateRight();

        if (Input.GetKeyDown(KeyCode.W) || Input.GetKeyDown(KeyCode.UpArrow)) RotateUp();
        if (Input.GetKeyDown(KeyCode.S) || Input.GetKeyDown(KeyCode.DownArrow)) RotateDown();
#endif
    }

    /// <summary>
    /// Поворот влево (клавиша A или UI)
    /// </summary>
    public void RotateLeft()
    {
        ChangeYawIndex(-1);
    }

    /// <summary>
    /// Поворот вправо (клавиша D или UI)
    /// </summary>
    public void RotateRight()
    {
        ChangeYawIndex(1);
    }

    /// <summary>
    /// Наклон вверх на потолок (клавиша W)
    /// </summary>
    public void RotateUp()
    {
        ChangePitchIndex(-1);
    }

    /// <summary>
    /// Наклон вниз на стол (клавиша S)
    /// </summary>
    public void RotateDown()
    {
        ChangePitchIndex(1);
    }

    private void ChangeYawIndex(int direction)
    {
        if (_targetYawAngles == null || _targetYawAngles.Length == 0) return;

        int newIndex = _currentIndex + direction;

        if (_isCyclic)
        {
            if (newIndex >= _targetYawAngles.Length) newIndex = 0;
            else if (newIndex < 0) newIndex = _targetYawAngles.Length - 1;
        }
        else
        {
            newIndex = Mathf.Clamp(newIndex, 0, _targetYawAngles.Length - 1);
            if (newIndex == _currentIndex) return;
        }

        _currentIndex = newIndex;
        StartSmoothRotation();
    }

    private void ChangePitchIndex(int direction)
    {
        if (_targetPitchAngles == null || _targetPitchAngles.Length == 0) return;

        // По вертикали поворот не зацикливаем, чтобы не переворачивать игрока вверх ногами
        int newIndex = Mathf.Clamp(_currentPitchIndex + direction, 0, _targetPitchAngles.Length - 1);
        if (newIndex == _currentPitchIndex) return;

        _currentPitchIndex = newIndex;
        StartSmoothRotation();
    }

    private void StartSmoothRotation()
    {
        float targetYaw = (_targetYawAngles != null && _targetYawAngles.Length > 0)
            ? _targetYawAngles[_currentIndex]
            : transform.eulerAngles.y;

        float targetPitch = (_targetPitchAngles != null && _targetPitchAngles.Length > 0)
            ? _targetPitchAngles[_currentPitchIndex]
            : 0f;

        Quaternion targetRotation = Quaternion.Euler(targetPitch, targetYaw, 0f);

        if (_rotationCoroutine != null)
        {
            StopCoroutine(_rotationCoroutine);
        }

        _rotationCoroutine = StartCoroutine(SmoothRotateRoutine(targetRotation));
    }

    private IEnumerator SmoothRotateRoutine(Quaternion targetRotation)
    {
        Quaternion startRotation = transform.rotation;
        float elapsed = 0f;

        while (elapsed < _rotationDuration)
        {
            elapsed += Time.deltaTime;
            float progress = Mathf.Clamp01(elapsed / _rotationDuration);
            float curveValue = _smoothCurve.Evaluate(progress);

            transform.rotation = Quaternion.Slerp(startRotation, targetRotation, curveValue);
            yield return null;
        }

        transform.rotation = targetRotation;
        _rotationCoroutine = null;
    }

    private void ApplyInstantRotation()
    {
        float yaw = (_targetYawAngles != null && _targetYawAngles.Length > 0)
            ? _targetYawAngles[_currentIndex]
            : 0f;

        float pitch = (_targetPitchAngles != null && _targetPitchAngles.Length > 0)
            ? _targetPitchAngles[_currentPitchIndex]
            : 0f;

        transform.rotation = Quaternion.Euler(pitch, yaw, 0f);
    }
}