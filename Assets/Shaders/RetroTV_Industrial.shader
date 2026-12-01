Shader "DeltaTime/RetroTV_Industrial"
{
    Properties
    {
        [Header(Casing Colors)]
        _CaseColor ("TV Casing Color", Color) = (0.22, 0.24, 0.23, 1)
        _EdgeColor ("Edge Scuff / Highlight Color", Color) = (0.36, 0.38, 0.36, 1)

        [Header(Surface Detail)]
        _GrainScale ("Plastic Grain Scale", Float) = 35.0
        _WearStrength ("Edge Scuff Amount", Range(0, 1)) = 0.45

        [Header(Lighting and Readability)]
        _AmbientStrength ("Ambient in Darkness", Range(0, 0.5)) = 0.10
        _LightWrap ("Panel Light Wrap (Visibility)", Range(0, 1)) = 0.35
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

            // Ровно 48 байт (3 блока по 16 байт) — идеальное совпадение с Properties
            CBUFFER_START(UnityPerMaterial)
                float4 _CaseColor;
                float4 _EdgeColor;
                float _GrainScale;
                float _WearStrength;
                float _AmbientStrength;
                float _LightWrap;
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
                p = frac(p * float2(234.12, 789.45));
                p += dot(p, p + 31.17);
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

                // 1. Зернистая текстура литого шероховатого пластика
                float grain = Hash21(floor(IN.positionWS.xz * _GrainScale + IN.positionWS.y * _GrainScale)) * 0.08;

                // 2. Процедурные потертости и сколы на ребрах корпуса
                float noise = ValueNoise(IN.positionWS.xy * 20.0 + IN.positionWS.yz * 20.0);
                float scuffs = smoothstep(1.0 - _WearStrength * 0.5, 1.0, noise);

                half3 albedo = lerp(_CaseColor.rgb - grain, _EdgeColor.rgb, scuffs);

                // 3. Расчет света с технологией Light Wrap (чтобы передняя панель под лампой не чернела)
                Light mainLight = GetMainLight(TransformWorldToShadowCoord(IN.positionWS));
                float NdotL_main = saturate((dot(normalWS, mainLight.direction) + _LightWrap) / (1.0 + _LightWrap));
                half3 directLighting = mainLight.color * NdotL_main * mainLight.shadowAttenuation;

                #ifdef _ADDITIONAL_LIGHTS
                uint pixelLightCount = GetAdditionalLightsCount();
                for (uint lightIndex = 0u; lightIndex < pixelLightCount; ++lightIndex)
                {
                    Light addLight = GetAdditionalLight(lightIndex, IN.positionWS);
                    float NdotL_add = saturate((dot(normalWS, addLight.direction) + _LightWrap) / (1.0 + _LightWrap));
                    directLighting += addLight.color * NdotL_add * addLight.distanceAttenuation;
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