using UnityEngine;
using UnityEditor;

[InitializeOnLoad]
public static class OceanSetup
{
    static OceanSetup()
    {
        EditorApplication.delayCall += RunOnce;
    }

    static void RunOnce()
    {
        var ocean = GameObject.Find("Ocean");
        if (ocean == null) return;

        var comp = ocean.GetComponent<Ocean>();
        if (comp == null) return;

        if (comp.viewer == null)
        {
            var cam = Camera.main;
            if (cam != null)
            {
                comp.viewer = cam.transform;
                Debug.Log("[OceanSetup] Viewer → Main Camera");
            }
        }

        if (comp.waterMaterial == null)
        {
            var guids = AssetDatabase.FindAssets("OceanWater t:Material");
            if (guids.Length > 0)
            {
                comp.waterMaterial = AssetDatabase.LoadAssetAtPath<Material>(
                    AssetDatabase.GUIDToAssetPath(guids[0]));
                Debug.Log("[OceanSetup] Material assigned");
            }
        }
    }
}
