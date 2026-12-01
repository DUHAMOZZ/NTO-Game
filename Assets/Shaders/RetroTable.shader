Shader "DeltaTime/RetroTable"
{
    Properties
    {
        _WoodColor ("Основной цвет дерева", Color) = (0.26, 0.15, 0.09, 1)
        _GrainColor ("Цвет волокон дерева", Color) = (0.15, 0.08, 0.05, 1)
        _WearColor ("Цвет потертостей / царапин", Color) = (0.38, 0.28, 0.18, 1)
        _StainColor ("Цвет грязи / разводов", Color) = (0.09, 0.07, 0.05, 1)

        [Header(Texture Scale)]
        _WoodScale ("Масштаб волокон", Float) = 2.5
        _GrainStretch ("Вытянутость волокон", Float) = 4.0

        [Header(Wear and Grime)]
        _WearAmount ("Интенсивность потертостей", Range(0, 1)) = 0.55
        _StainAmount ("Пятна и разводы (кофе / пыль)", Range(0, 1)) = 0.65

        [Header(Darkness Fix)]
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
                half4 _WoodColor;
                half4 _GrainColor;
                half4 _WearColor;
                half4 _StainColor;
                float _WoodScale;
                float _GrainStretch;
                float _WearAmount;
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
                    p *= 2.15;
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
                float3 normalWS = normalize(IN.normalWS);
                float3 absNorm = abs(normalWS);

                // Трипланарная проекция: развертка зависит от ориентации грани
                // (столешница берет XZ, боковины и ножки - XY или YZ)
                float2 uv;
                if (absNorm.y > absNorm.x && absNorm.y > absNorm.z)
                    uv = IN.positionWS.xz * _WoodScale;
                else if (absNorm.x > absNorm.z)
                    uv = IN.positionWS.zy * _WoodScale;
                else
                    uv = IN.positionWS.xy * _WoodScale;

                // 1. Продольные волокна древесины / шпона
                float2 grainUV = float2(uv.x, uv.y * _GrainStretch);
                float grainNoise = FBM(grainUV * 0.8);
                float woodRings = sin(uv.x * 14.0 + grainNoise * 5.0) * 0.5 + 0.5;
                woodRings = pow(woodRings, 1.6);

                // 2. Мелкие царапины и микрорельеф
                float scratchNoise = Hash21(floor(uv * 120.0));
                float scratches = step(0.965, scratchNoise) * _WearAmount;

                // 3. Застарелые пятна от кружек, разводы грязи и пыль по углам
                float grimePattern = FBM(uv * 1.3);
                float stainMask = smoothstep(0.48, 0.72, grimePattern) * _StainAmount;

                // Смешивание слоев текстуры
                half3 surfaceColor = lerp(_WoodColor.rgb, _GrainColor.rgb, woodRings * 0.65);
                surfaceColor = lerp(surfaceColor, _WearColor.rgb, scratches);
                surfaceColor = lerp(surfaceColor, _StainColor.rgb, stainMask);

                // Освещение (Прямой свет)
                Light mainLight = GetMainLight(TransformWorldToShadowCoord(IN.positionWS));
                half3 directLighting = LightingLambert(mainLight.color, mainLight.direction, normalWS) * mainLight.shadowAttenuation;

                // Точечные светильники диспетчерской (Point Light 1 и 1 (1))
                #ifdef _ADDITIONAL_LIGHTS
                uint pixelLightCount = GetAdditionalLightsCount();
                for (uint lightIndex = 0u; lightIndex < pixelLightCount; ++lightIndex)
                {
                    Light addLight = GetAdditionalLight(lightIndex, IN.positionWS);
                    directLighting += LightingLambert(addLight.color, addLight.direction, normalWS) * addLight.distanceAttenuation * addLight.shadowAttenuation;
                }
                #endif

                // Мягкий эмбиент без паразитной засветки
                half3 ambient = SampleSH(normalWS) * _AmbientStrength;

                half3 finalColor = surfaceColor * (directLighting + ambient);
                finalColor = MixFog(finalColor, IN.fogFactor);

                return half4(finalColor, 1.0);
            }
            ENDHLSL
        }

        UsePass "Universal Render Pipeline/Lit/ShadowCaster"
        UsePass "Universal Render Pipeline/Lit/DepthOnly"
    }
}