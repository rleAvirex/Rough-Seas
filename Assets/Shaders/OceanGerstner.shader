Shader "Custom/OceanGerstner"
{
    Properties
    {
        _BaseColor ("Base Color", Color) = (0.05, 0.25, 0.4, 1.0)
        _ShallowColor ("Shallow Color", Color) = (0.2, 0.6, 0.75, 1.0)
        _DeepColor ("Deep Color", Color) = (0.02, 0.08, 0.18, 1.0)
        _FoamColor ("Foam Color", Color) = (0.9, 0.95, 1.0, 1.0)
        _WaveA ("Wave A (dir, steepness, wavelength)", Vector) = (1, 0, 0.3, 16)
        _WaveB ("Wave B (dir, steepness, wavelength)", Vector) = (0, 1, 0.3, 8)
        _WaveC ("Wave C (dir, steepness, wavelength)", Vector) = (1, 1, 0.3, 4)
        _WaveD ("Wave D (dir, steepness, wavelength)", Vector) = (1, -1, 0.2, 2.5)
        _FoamThreshold ("Foam Threshold", Range(0, 1)) = 0.5
        _Glossiness ("Smoothness", Range(0, 1)) = 0.85
        _FresnelPower ("Fresnel Power", Range(0, 5)) = 2.0
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" }
        LOD 300

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile _ _ADDITIONAL_LIGHTS
            #pragma multi_compile _ _SOFT_SHADOWS
            #pragma multi_compile_fog

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float2 uv         : TEXCOORD0;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float3 normalWS   : TEXCOORD1;
                float2 uv         : TEXCOORD2;
                float  foam       : TEXCOORD3;
                float  fogFactor  : TEXCOORD4;
            };

            CBUFFER_START(UnityPerMaterial)
                half4 _BaseColor;
                half4 _ShallowColor;
                half4 _DeepColor;
                half4 _FoamColor;
                float4 _WaveA;
                float4 _WaveB;
                float4 _WaveC;
                float4 _WaveD;
                float  _FoamThreshold;
                float  _Glossiness;
                float  _FresnelPower;
            CBUFFER_END

            // Gerstner wave: dir.xy is direction (xz), z is steepness, w is wavelength.
            void Gerstner(float4 wave, float3 inPos, inout float3 tangent, inout float3 binormal, inout float foam, inout float3 displaced)
            {
                float2 d = normalize(wave.xy);
                float wavelength = wave.w;
                float k = 2.0 * PI / wavelength;
                float c = sqrt(9.8 / k);            // dispersion relation sets wave speed
                float f = k * (dot(d, inPos.xz) - c * _Time.y);
                float a = wavelength / (2.0 * PI);
                float steepness = wave.z;

                // Accumulated steepness drives foam
                foam += steepness * cos(f);

                displaced.x += steepness * a * d.x * cos(f);
                displaced.z += steepness * a * d.y * cos(f);
                displaced.y += a * sin(f);

                tangent += float3(
                    -steepness * d.x * d.x * sin(f),
                     d.x * cos(f),
                    -steepness * d.x * d.y * sin(f)
                );
                binormal += float3(
                    -steepness * d.x * d.y * sin(f),
                     d.y * cos(f),
                    -steepness * d.y * d.y * sin(f)
                );
            }

            Varyings vert(Attributes input)
            {
                Varyings output;

                // Treat the plane's object-space xz as the ocean surface base.
                // Mesh vertices are (px, 0, pz) so use x and z
                float3 p = float3(input.positionOS.x, 0.0, input.positionOS.z);
                float3 tangent  = float3(1, 0, 0);
                float3 binormal = float3(0, 0, 1);
                float3 displaced = p;
                float  foamAcc = 0.0;

                Gerstner(_WaveA, p, tangent, binormal, foamAcc, displaced);
                Gerstner(_WaveB, p, tangent, binormal, foamAcc, displaced);
                Gerstner(_WaveC, p, tangent, binormal, foamAcc, displaced);
                Gerstner(_WaveD, p, tangent, binormal, foamAcc, displaced);

                float3 normalOS = normalize(cross(binormal, tangent));

                VertexPositionInputs posInputs = GetVertexPositionInputs(displaced);
                // GetVertexNormalInputs expects float4 tangent (w = handedness)
                VertexNormalInputs  normInputs = GetVertexNormalInputs(normalOS, float4(tangent, 1.0));

                output.positionCS = posInputs.positionCS;
                output.positionWS = posInputs.positionWS;
                output.normalWS   = normInputs.normalWS;
                output.uv         = input.uv;
                output.foam       = foamAcc;
                output.fogFactor  = ComputeFogFactor(posInputs.positionCS.z);
                return output;
            }

            half4 frag(Varyings input) : SV_Target
            {
                input.normalWS = normalize(input.normalWS);

                // Choppy look: blend a stylized highlight off steep normal tilt.
                float chop = saturate(input.foam * 0.5 + 0.5);

                // Color gradient between deep and shallow based on wave height.
                float depthFactor = saturate(input.positionWS.y * 0.6 + 0.4);
                half3 baseCol = lerp(_DeepColor.rgb, _ShallowColor.rgb, depthFactor * chop);

                // Fresnel reflection boost toward the base color.
                float3 viewDirWS = GetWorldSpaceNormalizeViewDir(input.positionWS);
                float fresnel = pow(1.0 - saturate(dot(viewDirWS, input.normalWS)), _FresnelPower);
                baseCol = lerp(baseCol, _BaseColor.rgb, fresnel * 0.6);

                // Foam on wave crests.
                half foam = smoothstep(_FoamThreshold, _FoamThreshold + 0.25, input.foam);
                half3 color = lerp(baseCol, _FoamColor.rgb, foam);

                // URP PBR lighting.
                Light mainLight = GetMainLight(TransformWorldToShadowCoord(input.positionWS));
                half3 lighting = mainLight.color * mainLight.distanceAttenuation;
                half3 diffuse = color * (lighting * saturate(dot(input.normalWS, mainLight.direction)));

                float3 halfDir = normalize(mainLight.direction + viewDirWS);
                float specAngle = saturate(dot(input.normalWS, halfDir));
                half3 specular = pow(specAngle, _Glossiness * 128.0) * mainLight.color * _Glossiness;

                half3 ambient = color * 0.25;
                half3 finalColor = ambient + diffuse + specular * (0.5 + fresnel);

                finalColor = MixFog(finalColor, input.fogFactor);
                return half4(finalColor, 1.0);
            }
            ENDHLSL
        }
    }

    FallBack "Hidden/Universal Render Pipeline/FallbackError"
}
