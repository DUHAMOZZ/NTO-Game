Shader "DeltaTime/RetroDeskLamp"
{
    Properties
    {
        [Header(Lamp Mode)]
        [KeywordEnum(MetalBody, LightBulb, AutoDetect)] _Mode ("Part Mode", Float) = 0

        [Header(Metal Body)]
        _BodyColor ("Body Enamel Color", Color) = (0.13, 0.18, 0.14, 1)
        _MetalUnderColor ("Chipped Metal Color", Color) = (0.34, 0.35, 0.34, 1)
        _WearAmount ("Wear / Chips Amount", Range(0, 1)) = 0.45
        _WearScale ("Chips Scale", Float) = 22.0

        [Header(Emission Bulb)]
        [HDR] _EmissionColor ("Bulb Glow Color", Color) = (1.0, 0.96, 0.84, 1)
        _EmissionIntensity ("Bulb Brightness", Range(0, 10)) = 3.8

        [Header(Darkness and Ambient)]
        _AmbientStrength ("Ambient in Darkness", Range(0, 0.5)) = 0.05
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Cull Mode (0=Double Sided)", Float) = 0
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }
        Cull [_Cull]

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0

            #pragma shader_feature_local _MODE_METALBODY _MODE_LIGHTBULB _MODE_AUTODETECT

            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _BodyColor;
                float4 _MetalUnderColor;
                float4 _EmissionColor;
                float _WearAmount;
                float _WearScale;
                float _EmissionIntensity;
                float _AmbientStrength;
                float _Mode;
                float _Cull;
                float2 _Pad;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float3 normalWS   : TEXCOORD1;
                float fogFactor   : TEXCOORD2;
            };

            float Hash21(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float ValueNoise(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(Hash21(i), Hash21(i + float2(1.0, 0.0)), f.x),
                            lerp(Hash21(i + float2(0.0, 1.0)), Hash21(i + float2(1.0, 1.0)), f.x), f.y);
            }

            Varyings vert(Attributes IN)
            {
                Varyings OUT = (Varyings)0;
                VertexPositionInputs posInputs = GetVertexPositionInputs(IN.positionOS.xyz);
                VertexNormalInputs normInputs = GetVertexNormalInputs(IN.normalOS);

                OUT.positionCS = posInputs.positionCS;
                OUT.positionWS = posInputs.positionWS;
                OUT.normalWS   = normInputs.normalWS;
                OUT.fogFactor  = ComputeFogFactor(posInputs.positionCS.z);
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                float3 normalWS = normalize(IN.normalWS);

                #if defined(_MODE_LIGHTBULB)
                    half3 bulbColor = _EmissionColor.rgb * _EmissionIntensity;
                    return half4(bulbColor, 1.0);
                #endif

                float noise = ValueNoise(IN.positionWS.xy * _WearScale + IN.positionWS.yz * _WearScale);
                float chips = step(1.0 - _WearAmount * 0.4, noise);
                half3 albedo = lerp(_BodyColor.rgb, _MetalUnderColor.rgb, chips);

                Light mainLight = GetMainLight(TransformWorldToShadowCoord(IN.positionWS));
                half3 directLighting = LightingLambert(mainLight.color, mainLight.direction, normalWS) * mainLight.shadowAttenuation;

                #ifdef _ADDITIONAL_LIGHTS
                uint pixelLightCount = GetAdditionalLightsCount();
                for (uint lightIndex = 0u; lightIndex < pixelLightCount; ++lightIndex)
                {
                    Light addLight = GetAdditionalLight(lightIndex, IN.positionWS);
                    directLighting += LightingLambert(addLight.color, addLight.direction, normalWS) * addLight.distanceAttenuation;
                }
                #endif

                half3 ambient = SampleSH(normalWS) * _AmbientStrength;
                half3 finalColor = albedo * (directLighting + ambient);

                #if defined(_MODE_AUTODETECT)
                    float isUnderside = smoothstep(-0.15, -0.5, normalWS.y);
                    half3 glow = _EmissionColor.rgb * (_EmissionIntensity * isUnderside);
                    finalColor = lerp(finalColor, glow, isUnderside);
                #endif

                finalColor = MixFog(finalColor, IN.fogFactor);
                return half4(finalColor, 1.0);
            }
            ENDHLSL
        }

        UsePass "Universal Render Pipeline/Lit/ShadowCaster"
        UsePass "Universal Render Pipeline/Lit/DepthOnly"
    }
}