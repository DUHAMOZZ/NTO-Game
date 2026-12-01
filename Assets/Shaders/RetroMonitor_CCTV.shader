Shader "DeltaTime/RetroMonitor_CCTV"
{
    Properties
    {
        [Header(Plastic Casing)]
        _PlasticColor ("Beige ABS Plastic Color", Color) = (0.42, 0.41, 0.38, 1)
        _YellowingColor ("Aged UV Yellowing Color", Color) = (0.46, 0.42, 0.33, 1)
        _VentSlotColor ("Ventilation Slots Color", Color) = (0.08, 0.08, 0.08, 1)
        
        [Header(Surveillance Vents)]
        _VentFrequency ("Vent Frequency", Float) = 35.0
        _VentThickness ("Vent Slot Width", Range(0.1, 0.8)) = 0.45
        _YellowingAmount ("Aging / Yellowing Strength", Range(0, 1)) = 0.5

        [Header(Darkness Fix)]
        _AmbientStrength ("Ambient in Darkness", Range(0, 0.5)) = 0.03
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0

            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _PlasticColor;
                float4 _YellowingColor;
                float4 _VentSlotColor;
                float _VentFrequency;
                float _VentThickness;
                float _YellowingAmount;
                float _AmbientStrength;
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
                p = frac(p * float2(345.12, 123.45));
                p += dot(p, p + 67.89);
                return frac(p.x * p.y);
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

                float ageNoise = Hash21(floor(IN.positionWS.xy * 6.0)) * 0.4;
                half3 plastic = lerp(_PlasticColor.rgb, _YellowingColor.rgb, _YellowingAmount * (0.6 + ageNoise));

                float ventLines = frac(IN.positionWS.y * _VentFrequency);
                float isVent = step(ventLines, _VentThickness);

                float isSideOrBack = step(0.3, abs(normalWS.x)) + step(0.3, max(0.0, -normalWS.z));
                isVent *= saturate(isSideOrBack);

                half3 albedo = lerp(plastic, _VentSlotColor.rgb, isVent * 0.85);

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
                finalColor = MixFog(finalColor, IN.fogFactor);

                return half4(finalColor, 1.0);
            }
            ENDHLSL
        }

        UsePass "Universal Render Pipeline/Lit/ShadowCaster"
        UsePass "Universal Render Pipeline/Lit/DepthOnly"
    }
}