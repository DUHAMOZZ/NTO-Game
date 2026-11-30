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