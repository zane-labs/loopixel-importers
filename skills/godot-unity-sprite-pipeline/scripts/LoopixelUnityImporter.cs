// Loopixel Unity Sprite Sheet Importer & Clip Builder (MIT License)
// Drop this script into any Assets/Editor/ folder in Unity 2021 LTS, 2022 LTS, or Unity 6.
// Select one or more Loopixel sprite_*.png textures in the Project window, then run:
//   Tools > Loopixel > Slice & Build Clips

#if UNITY_EDITOR
using System;
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEngine;

namespace Loopixel.Editor
{
    public static class LoopixelUnityImporter
    {
        private static readonly string[] QuadDirs = { "walk_front", "walk_right", "walk_back", "walk_left" };

        [MenuItem("Tools/Loopixel/Slice & Build Clips", true)]
        private static bool ValidateSelection()
        {
            foreach (var obj in Selection.objects)
            {
                if (obj is Texture2D) return true;
            }
            return false;
        }

        [MenuItem("Tools/Loopixel/Slice & Build Clips")]
        public static void ImportSelectedSheets()
        {
            int processed = 0;
            foreach (var obj in Selection.objects)
            {
                if (obj is not Texture2D tex) continue;
                string assetPath = AssetDatabase.GetAssetPath(tex);
                if (string.IsNullOrEmpty(assetPath)) continue;

                ProcessTexture(assetPath);
                processed++;
            }

            if (processed == 0)
            {
                EditorUtility.DisplayDialog("Loopixel Importer", "Select one or more sprite_*.png textures in the Project window first.", "OK");
            }
            else
            {
                AssetDatabase.SaveAssets();
                AssetDatabase.Refresh();
                Debug.Log($"[Loopixel] Processed {processed} sprite sheet(s) with Point filter, Multiple slicing, and 10 fps AnimationClips.");
            }
        }

        [Serializable]
        private class ManifestSprite { public string name; public ManifestRect rect; public ManifestPivot pivot; }
        [Serializable]
        private class ManifestRect { public float x; public float y; public float w; public float h; }
        [Serializable]
        private class ManifestPivot { public float x; public float y; }
        [Serializable]
        private class ManifestAnim { public string name; public float fps; public bool loop; public string[] sprites; }
        [Serializable]
        private class UnityManifest
        {
            public int pixelsPerUnit;
            public ManifestSprite[] sprites;
            public ManifestAnim[] animations;
        }

        private static void ProcessTexture(string assetPath)
        {
            var importer = AssetImporter.GetAtPath(assetPath) as TextureImporter;
            if (importer == null) return;

            // Read true source pixel dimensions without NPOT scaling distortion (fixes 48px=384x192 & 96px=768x384)
            importer.GetSourceTextureWidthAndHeight(out int width, out int height);
            if (width <= 0 || height <= 0)
            {
                Debug.LogError($"[Loopixel] {assetPath}: unable to read source dimensions.");
                return;
            }

            string folder = Path.GetDirectoryName(assetPath) ?? "Assets";
            string baseName = Path.GetFileNameWithoutExtension(assetPath);
            string manifestPath = Path.Combine(folder, baseName + "_unity.json").Replace("\\", "/");

            var metas = new List<SpriteMetaData>();
            var animGroups = new Dictionary<string, List<string>>();
            var animLoops = new Dictionary<string, bool>();
            float fps = 10f;
            int ppu = Mathf.Max(1, width / 8);

            if (File.Exists(manifestPath))
            {
                var manifest = JsonUtility.FromJson<UnityManifest>(File.ReadAllText(manifestPath));
                if (manifest != null && manifest.sprites != null && manifest.sprites.Length > 0)
                {
                    if (manifest.pixelsPerUnit > 0) ppu = manifest.pixelsPerUnit;
                    foreach (var s in manifest.sprites)
                    {
                        metas.Add(new SpriteMetaData
                        {
                            name = s.name,
                            rect = new Rect(s.rect.x, s.rect.y, s.rect.w, s.rect.h),
                            alignment = (int)SpriteAlignment.Custom,
                            pivot = new Vector2(s.pivot != null ? s.pivot.x : 0.5f, s.pivot != null ? s.pivot.y : 0f),
                        });
                    }
                    if (manifest.animations != null)
                    {
                        foreach (var a in manifest.animations)
                        {
                            if (a.fps > 0) fps = a.fps;
                            animGroups[a.name] = new List<string>(a.sprites ?? Array.Empty<string>());
                            animLoops[a.name] = a.loop;
                        }
                    }
                }
            }

            if (metas.Count == 0)
            {
                const int cols = 8;
                if (width % cols != 0)
                {
                    Debug.LogError($"[Loopixel] {assetPath}: width {width} is not divisible by 8 frames.");
                    return;
                }

                int cell = width / cols;
                if (height % cell != 0)
                {
                    Debug.LogError($"[Loopixel] {assetPath}: height {height} is not a multiple of {cell}px frame size.");
                    return;
                }
                int rows = height / cell;
                ppu = cell;

                for (int r = 0; r < rows; r++)
                {
                    string animName = rows == 4 ? QuadDirs[r] : (rows == 1 ? baseName : $"{baseName}_row{r}");
                    var names = new List<string>();
                    for (int c = 0; c < cols; c++)
                    {
                        string sliceName = $"{animName}_{c:D2}";
                        float yBottomUp = height - ((r + 1) * cell);
                        metas.Add(new SpriteMetaData
                        {
                            name = sliceName,
                            rect = new Rect(c * cell, yBottomUp, cell, cell),
                            alignment = (int)(rows == 4 ? SpriteAlignment.BottomCenter : SpriteAlignment.Center),
                            pivot = new Vector2(0.5f, rows == 4 ? 0f : 0.5f),
                        });
                        names.Add(sliceName);
                    }
                    animGroups[animName] = names;
                    animLoops[animName] = true;
                }
            }

            importer.textureType = TextureImporterType.Sprite;
            importer.spriteImportMode = SpriteImportMode.Multiple;
            importer.npotScale = TextureImporterNPOTScale.None;
            importer.filterMode = FilterMode.Point;
            importer.textureCompression = TextureImporterCompression.Uncompressed;
            importer.mipmapEnabled = false;
            importer.spritePixelsPerUnit = Mathf.Max(1, ppu);

#pragma warning disable 0618
            importer.spritesheet = metas.ToArray();
#pragma warning restore 0618
            EditorUtility.SetDirty(importer);
            importer.SaveAndReimport();

            BuildAnimationClips(assetPath, animGroups, animLoops, fps);
        }

        private static void BuildAnimationClips(string assetPath, Dictionary<string, List<string>> animGroups, Dictionary<string, bool> animLoops, float fps)
        {
            UnityEngine.Object[] allAssets = AssetDatabase.LoadAllAssetsAtPath(assetPath);
            var spriteLookup = new Dictionary<string, Sprite>();
            foreach (var asset in allAssets)
            {
                if (asset is Sprite s) spriteLookup[s.name] = s;
            }

            string folder = Path.GetDirectoryName(assetPath) ?? "Assets";
            string baseName = Path.GetFileNameWithoutExtension(assetPath);

            foreach (var kv in animGroups)
            {
                var clip = new AnimationClip
                {
                    frameRate = fps,
                };
                var settings = AnimationUtility.GetAnimationClipSettings(clip);
                settings.loopTime = !animLoops.TryGetValue(kv.Key, out bool shouldLoop) || shouldLoop;
                AnimationUtility.SetAnimationClipSettings(clip, settings);

                var binding = new EditorCurveBinding
                {
                    type = typeof(SpriteRenderer),
                    path = "",
                    propertyName = "m_Sprite",
                };

                var keyframes = new List<ObjectReferenceKeyframe>();
                float step = 1f / fps;
                for (int i = 0; i < kv.Value.Count; i++)
                {
                    if (!spriteLookup.TryGetValue(kv.Value[i], out Sprite sp)) continue;
                    keyframes.Add(new ObjectReferenceKeyframe
                    {
                        time = i * step,
                        value = sp,
                    });
                }

                AnimationUtility.SetObjectReferenceCurve(clip, binding, keyframes.ToArray());

                string clipPath = Path.Combine(folder, $"{baseName}_{kv.Key}.anim").Replace("\\", "/");
                var existing = AssetDatabase.LoadAssetAtPath<AnimationClip>(clipPath);
                if (existing != null)
                {
                    EditorUtility.CopySerialized(clip, existing);
                    EditorUtility.SetDirty(existing);
                }
                else
                {
                    AssetDatabase.CreateAsset(clip, clipPath);
                }
            }
        }
    }
}
#endif
