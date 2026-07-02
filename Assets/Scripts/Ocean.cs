using UnityEngine;

[ExecuteAlways]
public class Ocean : MonoBehaviour
{
    [Header("Mesh resolution")]
    [Range(4, 256)]
    public int resolution = 64;
    public float size = 200f;

    [Header("Appearance")]
    public Material waterMaterial;
    public Transform viewer;
    public float viewerAlignHeight = 0f;

    MeshFilter meshFilter;
    Mesh mesh;
    int cachedResolution = -1;
    float cachedSize = -1f;

    void OnEnable()
    {
        if (meshFilter == null)
            meshFilter = GetComponent<MeshFilter>();
        if (meshFilter == null)
            meshFilter = gameObject.AddComponent<MeshFilter>();

        var mr = GetComponent<MeshRenderer>();
        if (mr == null)
            mr = gameObject.AddComponent<MeshRenderer>();

        if (waterMaterial != null)
            mr.material = waterMaterial;

        // Create mesh once, reuse it
        if (mesh == null)
        {
            mesh = new Mesh();
            mesh.name = "Ocean procedural mesh";
            mesh.indexFormat = UnityEngine.Rendering.IndexFormat.UInt16;
            meshFilter.mesh = mesh;
        }

        BuildMeshIfNeeded();
    }

    void BuildMesh()
    {
        if (mesh == null) return;

        int vertCount = (resolution + 1) * (resolution + 1);
        var vertices = new Vector3[vertCount];
        var uvs = new Vector2[vertCount];

        float step = size / resolution;
        float half = size * 0.5f;

        for (int z = 0; z <= resolution; z++)
        {
            for (int x = 0; x <= resolution; x++)
            {
                float px = x * step - half;
                float pz = z * step - half;
                int i = z * (resolution + 1) + x;
                vertices[i] = new Vector3(px, 0f, pz);
                uvs[i] = new Vector2((float)x / resolution, (float)z / resolution);
            }
        }

        var triangles = new int[resolution * resolution * 6];
        int ti = 0;
        for (int z = 0; z < resolution; z++)
        {
            for (int x = 0; x < resolution; x++)
            {
                int a = z * (resolution + 1) + x;
                int b = a + 1;
                int c = a + (resolution + 1);
                int d = c + 1;

                triangles[ti++] = a;
                triangles[ti++] = c;
                triangles[ti++] = b;
                triangles[ti++] = b;
                triangles[ti++] = c;
                triangles[ti++] = d;
            }
        }

        // Clear and rebuild in-place - no destruction/allocation
        mesh.Clear();
        mesh.vertices = vertices;
        mesh.uv = uvs;
        mesh.triangles = triangles;
        mesh.RecalculateBounds();
        // Note: Normals/tangents not needed - computed in shader via Gerstner
    }

    void BuildMeshIfNeeded()
    {
        // Only rebuild when resolution or size actually changes
        if (cachedResolution != resolution || Mathf.Abs(cachedSize - size) > 0.001f)
        {
            BuildMesh();
            cachedResolution = resolution;
            cachedSize = size;
        }
    }

    void LateUpdate()
    {
        if (viewer != null)
        {
            Vector3 pos = transform.position;
            pos.x = viewer.position.x;
            pos.z = viewer.position.z;
            pos.y = viewerAlignHeight;
            transform.position = pos;
        }
    }

    void OnValidate()
    {
        // Only rebuild mesh data in-place if mesh parameters changed
        if (mesh != null && meshFilter != null)
        {
            BuildMeshIfNeeded();
        }
    }

    void OnDisable()
    {
        // Clean up mesh asset when disabled (edit mode or runtime)
        if (mesh != null)
        {
            if (Application.isPlaying)
                Destroy(mesh);
            else
                DestroyImmediate(mesh);
            mesh = null;
        }
    }
}
