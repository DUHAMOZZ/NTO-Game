Shader "DeltaTime/RetroCeiling"
{
    Properties
    {
        _TileColor ("Цвет плит потолка", Color) = (0.32, 0.31, 0.28, 1)
        _RailColor ("Цвет каркаса решеток", Color) = (0.10, 0.10, 0.09, 1)
        _StainColor ("Цвет пятен сырости", Color) = (0.14, 0.12, 0.08, 1)
        _PanelScale ("Масштаб плит", Float) = 1.1
        _RailWidth ("Толщина перекладин", Range(0.005, 0.08)) = 0.035
        _StainAmount ("Сила протечек / плесени", Range(0, 1)) = 0.7
        _AmbientStrength ("Фоновое рассеивание (Ambient)", Range(0, 0.5)) = 0.03
    }

    SubShader
    {
        Tags 
        { 
            "RenderType" = "Opaque" 
            "RenderPipeline" = "UniversalPipeline" 
            "Queue" = "Geometry"
        }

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
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _TileColor;
                half4 _RailColor;
                half4 _StainColor;
                float _PanelScale;
                float _RailWidth;
                float _StainAmount;
                half _AmbientStrength;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS   : POSITION;
                float3 normalOS     : NORMAL;
            };

            struct Varyings
            {
                float4 positionCS   : SV_POSITION;
                float3 positionWS   : TEXCOORD0;
                float3 normalWS     : TEXCOORD1;
                float fogFactor     : TEXCOORD2;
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
                return lerp(lerp(Hash21(i), Hash21(i + float2(1, 0)), f.x),
                            lerp(Hash21(i + float2(0, 1)), Hash21(i + float2(1, 1)), f.x), f.y);
            }

            float FBM(float2 p)
            {
                float v = 0.0;
                float a = 0.5;
                for (int i = 0; i < 3; i++)
                {
                    v += a * ValueNoise(p);
                    p *= 2.11;
                    a *= 0.5;
                }
                return v;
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
                float2 uv = IN.positionWS.xz * _PanelScale;
                float2 tileID = floor(uv);
                float2 tileUV = frac(uv);

                // Расчет решетки каркаса
                float2 edge = min(tileUV, 1.0 - tileUV);
                float distToEdge = min(edge.x, edge.y);
                float delta = max(fwidth(distToEdge) * 1.2, 0.002);
                float railMask = smoothstep(_RailWidth, _RailWidth + delta, distToEdge);

                // Пористая текстура плит
                float porous = Hash21(floor(IN.positionWS.xz * 45.0)) * 0.09;
                float tileTone = (Hash21(tileID) - 0.5) * 0.06;

                // Пятна сырости
                float damp = FBM(IN.positionWS.xz * 0.75);
                float stainMask = smoothstep(0.45, 0.75, damp) * _StainAmount;

                half3 panelCol = _TileColor.rgb + tileTone - porous;
                panelCol = lerp(panelCol, _StainColor.rgb, stainMask);
                half3 albedo = lerp(_RailColor.rgb, panelCol, railMask);

                float3 normalWS = normalize(IN.normalWS);

                // 1. Прямой свет (Directional)
                Light mainLight = GetMainLight(TransformWorldToShadowCoord(IN.positionWS));
                half3 directLighting = LightingLambert(mainLight.color, mainLight.direction, normalWS) * mainLight.shadowAttenuation;

                // 2. Точечные источники в комнате (Point Light 1 и Point Light 1 (1))
                #ifdef _ADDITIONAL_LIGHTS
                uint pixelLightCount = GetAdditionalLightsCount();
                for (uint lightIndex = 0u; lightIndex < pixelLightCount; ++lightIndex)
                {
                    Light addLight = GetAdditionalLight(lightIndex, IN.positionWS);
                    directLighting += LightingLambert(addLight.color, addLight.direction, normalWS) * addLight.distanceAttenuation * addLight.shadowAttenuation;
                }
                #endif

                // 3. Минимальный фоновый свет (контролируемый, без просвечивания скайбокса)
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