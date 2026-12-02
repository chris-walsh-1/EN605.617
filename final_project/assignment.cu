#include <GL/glew.h>
#include <SDL3/SDL.h>

#include <cuda_runtime.h>
#include <cuda_gl_interop.h>

#include <glm/glm.hpp>
#include <glm/gtc/matrix_transform.hpp>
#include <glm/gtc/type_ptr.hpp>

#include <stdio.h>
#include <stdlib.h>
#include <iostream>
#include <vector>
#include <random>
#include <numeric>

#include "../library/vector_math.h"
#include "../library/model_loader.h"

/***** Shaders *****/
static const char* meshVS = R"(#version 430 core
layout(location=0) in vec3 aPos;
uniform mat4 uMVP;
out vec3 vPos;
void main(){ vPos = aPos; gl_Position = uMVP * vec4(aPos,1.0); })";

static const char* meshFS = R"(#version 430 core
layout(std430, binding=0) buffer Occ { float occ[]; };
uniform int uTargetTri;
in vec3 vPos;
out vec4 frag;
void main(){
    vec3 n = normalize(cross(dFdx(vPos), dFdy(vPos)));
    float shade = 0.35 + 0.65 * abs(dot(n, normalize(vec3(0.4,0.8,0.6))));
    vec3 base = vec3(0.7);                                    // neutral
    if (occ[gl_PrimitiveID] > 0.0) base = vec3(0.9,0.15,0.15); // occluder
    if (gl_PrimitiveID == uTargetTri) base = vec3(0.15,0.85,0.25); // target
    frag = vec4(base * shade, 1.0);
})";

static const char* lineVS = R"(#version 430 core
layout(location=0) in vec3 aPos;
uniform mat4 uMVP;
void main(){ gl_Position = uMVP * vec4(aPos,1.0); })";

static const char* lineFS = R"(#version 430 core
uniform vec4 uColor;
out vec4 frag;
void main(){ frag = uColor; })";

void log_compile_error(GLuint shader)
{
    GLint   len = 0;
    GLsizei slen = 0;
    glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &len);
    if(len > 1)
    {
        GLchar *compilerlog = (GLchar *)new GLchar *[len];
        glGetShaderInfoLog(shader, len, &slen, compilerlog);
        std::cout << "compiler log:\n" << compilerlog << '\n';
        delete[] compilerlog;
    }
}

bool check_compile_status(GLuint shader)
{
    int param = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &param);
    return (param == GL_TRUE);
}

bool check_link_status(GLuint shader_program_)
{
    int param = 0;
    glGetProgramiv(shader_program_, GL_LINK_STATUS, &param);
    return (param == GL_TRUE);
}

void log_link_error(GLuint shader_program_)
{
    GLint   len = 0;
    GLsizei slen = 0;
    glGetProgramiv(shader_program_, GL_INFO_LOG_LENGTH, &len);
    if(len > 1)
    {
        GLchar *linklog = (GLchar *)new GLchar *[len];
        glGetProgramInfoLog(shader_program_, len, &slen, linklog);
        std::cout << "Program Link Log:\n" << linklog << '\n';
        delete[] linklog;
    }
}

static GLuint createShaderProgram(const char* vs, const char* fs) {
    GLuint vertex_shader = glCreateShader(GL_VERTEX_SHADER);
    glShaderSource(vertex_shader, 1, &vs, NULL);
    glCompileShader(vertex_shader);
    if(!check_compile_status(vertex_shader))
    {
        std::cout << "Vertex" << " shader compile failed.\n";
        log_compile_error(vertex_shader);
        std::cout << "Vertex" << " Shader Source = \n";
        std::cout << vs << '\n';
        return 0;
    }

    GLuint fragment_shader = glCreateShader(GL_FRAGMENT_SHADER);
    glShaderSource(fragment_shader, 1, &fs, NULL);
    glCompileShader(fragment_shader);
    if(!check_compile_status(fragment_shader))
    {
        std::cout << "Fragment" << " shader compile failed.\n";
        log_compile_error(fragment_shader);
        std::cout << "Fragment" << " Shader Source = \n";
        std::cout << fs << '\n';
        return 0;
    }

    GLuint shader_program_ = glCreateProgram();

    glAttachShader(shader_program_, vertex_shader);
    glAttachShader(shader_program_, fragment_shader);
    glLinkProgram(shader_program_);
    if(!check_link_status(shader_program_))
    {
        std::cout << "Shader link failed\n";
        log_link_error(shader_program_);
        return 0;
    }
    return shader_program_;
}
/***** End of Shader Section ******/

/***** generateEquatorArcPoints function generated with the assistance of Chat GPT. Slightly modified after creation. *****/
/*
	Prompt: Help me write a function in c++ to calculate points along an arc 
	on the surface of a sphere. I want to generate a number of points around 
	the equator of a sphere given a starting azimuth, ending azimuth, and 
	number of points
*/
std::vector<Vec3> generateEquatorArcPoints(
    double radius,
    double startAzimuth,
    double endAzimuth,
    int numPoints,
    bool degrees = true)
{
	std::vector<Vec3> points;
    if (numPoints < 2) {
        return points;
    }

    const double pi = 3.14159265358979323846;

    if (degrees) {
        startAzimuth = startAzimuth * pi / 180.0;
        endAzimuth = endAzimuth * pi / 180.0;
    }

    points.reserve(numPoints);

    for (int i = 0; i < numPoints; ++i) {
        double t = static_cast<double>(i) / (numPoints - 1);
        double theta = startAzimuth + t * (endAzimuth - startAzimuth);

        Vec3 p;
        p.x = radius * std::cos(theta);
        p.y = 0.0;
        p.z = radius * std::sin(theta);

        points.push_back(p);
    }

    return points;
}

/***** generateSphereArcPoints function generated with the assistance of Chat GPT after generateEquatorArcPoints *****/
std::vector<Vec3> generateSphereArcPoints(
    double radius,
    double startAzimuth,
    double endAzimuth,
    double startPolar,
    double endPolar,
    int numPoints,
    bool degrees = true)
{
    std::vector<Vec3> points;

    if (numPoints < 2) {
        return points;
    }

    const double pi = 3.14159265358979323846;

    if (degrees) {
        startAzimuth *= pi / 180.0;
        endAzimuth   *= pi / 180.0;
        startPolar   *= pi / 180.0;
        endPolar     *= pi / 180.0;
    }

    points.reserve(numPoints * numPoints);

    for (int i = 0; i < numPoints; ++i) {
        double t = static_cast<double>(i) / (numPoints - 1);
        double theta = startAzimuth +
                       t * (endAzimuth - startAzimuth);

        for (int j = 0; j < numPoints; ++j) {
            double u = static_cast<double>(j) / (numPoints - 1);
            double phi = startPolar +
                         u * (endPolar - startPolar);

            Vec3 p;
            p.x = radius * std::sin(phi) * std::cos(theta);
            p.y = radius * std::cos(phi);
            p.z = radius * std::sin(phi) * std::sin(theta);

            points.push_back(p);
        }
    }

    return points;
}
/***** End of generated code *****/

struct Triangle
{
    Vec3 v0;
    Vec3 v1;
    Vec3 v2;
};

__constant__ float d_epsilon;

/***** Simple orbit camera *****/
struct Camera { float yaw = 0.6f, pitch = 0.4f, dist = 12.f; glm::vec3 target{0}; } cam;

/***** rayTriangleIntersect function code adapted from code from code implemented for course EN 605.767 - Applied computer graphics *****/
__device__ float rayTriangleIntersect(Vec3* origin, Vec3 direction, Triangle triangle)
{
    Vec3 e1 = vecSubtract(triangle.v1, triangle.v0);
    Vec3 e2 = vecSubtract(triangle.v2, triangle.v0);
    Vec3 q = vecCross(direction,e2);
    float a = vecDot(e1, q);

    if (a < d_epsilon) return 0;

    float f = 1.0f / a;
    Vec3 s = vecSubtract(*origin,triangle.v0);
    float u = f * vecDot(s, q);

    if (u < d_epsilon) return 0;

    Vec3 r = vecCross(s, e1);
    float v = f * vecDot(direction, r);

    if (v < d_epsilon || (u + v) > 1.0f) return 0;

    float t = f * vecDot(e2, r);

    if (t < d_epsilon) return 0;

    return t;
}

/***** Kernel to trace rays from a camera through a pixel to determine if they intersect a triangle *****/
__global__ void rayTraceKernel(int totalTriangles, float distance, Triangle targetTriangle, Vec3* vertices, uint32_t* indices, Vec3* camera, float* output, char* occluded)
{
    int triangle = blockIdx.x * blockDim.x + threadIdx.x; //This thread's pixel index

    //Set up return flag for threads beyond the total number of pixels
    if (triangle >= totalTriangles)
    {
        return;
    }

    Triangle thisThread;
    thisThread.v0 = vertices[indices[triangle * 3]];
    thisThread.v1 = vertices[indices[triangle * 3 + 1]];
    thisThread.v2 = vertices[indices[triangle * 3 + 2]];
    
    Vec3 direction = vecSubtract(vecMultiply(vecAdd(targetTriangle.v0, vecAdd(targetTriangle.v1, targetTriangle.v2)), 1.0f / 3.0f), *camera); //Calculate the direction of a ray through the pixel

    direction = vecNormalize(direction); //Normalize the direction vector

    float hit = rayTriangleIntersect(camera, direction, thisThread); //Check if the ray intersects the triangle

    if (hit > 0.0f && hit < distance-d_epsilon) {
        output[triangle] = hit;
        *occluded = 1;
    } else {
        output[triangle] = 0;
    }
}
/***** End of device code *****/

int main(int argc, char** argv)
{
	/***** Read inputs and calculate number of threads and blocks *****/
    int blockSize = 256;
	if (argc >= 2) {
		blockSize = atoi(argv[1]);
	}

    std::string inputFile = "input/cube.obj";
    if (argc >= 3) {
		inputFile = argv[2];
	}

    MeshData mesh;
    if (!loadModel(inputFile, mesh)) {
        std::cerr << "Failed to load model" << std::endl;
        return 1;
    }

	int totalTriangles = mesh.numTriangles();

    int numTargets = 1;
    if (argc >= 4) numTargets = atoi(argv[3]);
    numTargets = std::max(1, std::min(numTargets, totalTriangles));

	int blocks = (totalTriangles + blockSize -1) / blockSize;
	/**********/

    /***** Center model at origin and compute bounding sphere radius *****/
    Vec3 bmin = mesh.vertices[0], bmax = mesh.vertices[0];
    for (const Vec3& v : mesh.vertices) {
        bmin.x = fminf(bmin.x, v.x); bmax.x = fmaxf(bmax.x, v.x);
        bmin.y = fminf(bmin.y, v.y); bmax.y = fmaxf(bmax.y, v.y);
        bmin.z = fminf(bmin.z, v.z); bmax.z = fmaxf(bmax.z, v.z);
    }
    Vec3 center = { (bmin.x + bmax.x) * 0.5f, (bmin.y + bmax.y) * 0.5f, (bmin.z + bmax.z) * 0.5f };

    float boundingRadius = 0.0f;
    for (Vec3& v : mesh.vertices) {
        v.x -= center.x; v.y -= center.y; v.z -= center.z;
        boundingRadius = fmaxf(boundingRadius, sqrtf(v.x*v.x + v.y*v.y + v.z*v.z));
    }

    const float radiusMultiplier = 2.5f;   // camera sphere radius = multiplier * bounding radius
    const double cameraRadius = radiusMultiplier * boundingRadius;

    cam.dist = (float)cameraRadius * 2.0f;
    /***** *****/

    /***** Generate camera positions and setup target *****/
	std::vector<Vec3> cameras = generateSphereArcPoints(cameraRadius, 0.0, 360.0, 0.0, 180.0, 30);
    if (cameras.size() == 0)
	{
		return 0;
	}

    const int numCameras = (int)cameras.size();
    const int numPairs   = numCameras * numTargets;   // one result per (camera, target)

    // Randomly pick distinct target triangles
    //Random number generator code obtained from google search: "c++ random integer between 0 and 255"
	std::random_device rd; // Non-deterministic seed
    unsigned int seed = (argc >= 5) ? (unsigned int)atoi(argv[4]) : rd();
    std::cout << "Using random seed: " << seed << '\n';
	std::mt19937 gen(seed); // Mersenne Twister engine

    std::vector<int> targets(totalTriangles);
    std::iota(targets.begin(), targets.end(), 0);
    std::shuffle(targets.begin(), targets.end(), gen);
    targets.resize(numTargets);

    std::vector<Triangle> targetTris(numTargets);
    std::vector<Vec3>     targetCenters(numTargets);
    for (int t = 0; t < numTargets; t++) {
        targetTris[t].v0 = mesh.vertices[mesh.indices[targets[t] * 3]];
        targetTris[t].v1 = mesh.vertices[mesh.indices[targets[t] * 3 + 1]];
        targetTris[t].v2 = mesh.vertices[mesh.indices[targets[t] * 3 + 2]];
        targetCenters[t] = vecMultiply(vecAdd(targetTris[t].v0, vecAdd(targetTris[t].v1, targetTris[t].v2)), 1.0f / 3.0f);
        std::cout << "Target " << t << " = triangle " << targets[t] << ", center ("
                  << targetCenters[t].x << ", " << targetCenters[t].y << ", " << targetCenters[t].z << ")\n";
    }

    /**********/

    /***** CPU reference implementation: visibility count + timing per target *****/
    {
        const float cpuEps = 1.0e-5f;          // same value as d_epsilon on the GPU
        const bool  earlyExit = false;         // false = test every triangle like the GPU kernel (fair comparison)
        const double perfFreq = (double)SDL_GetPerformanceFrequency();
        double cpuTotalMs = 0.0;

        printf("\n--- CPU ray trace (%d cameras, %d triangles, %d targets) ---\n",
               numCameras, totalTriangles, numTargets);

        for (int t = 0; t < numTargets; t++) {
            Uint64 startTick = SDL_GetPerformanceCounter();

            int visibleCount = 0;
            const Vec3 tc = targetCenters[t];

            for (int c = 0; c < numCameras; c++) {
                const Vec3 o = cameras[c];

                // Ray from camera to target centroid
                float dx = tc.x - o.x, dy = tc.y - o.y, dz = tc.z - o.z;
                float distance = sqrtf(dx*dx + dy*dy + dz*dz);
                float inv = 1.0f / distance;
                float dirx = dx * inv, diry = dy * inv, dirz = dz * inv;

                bool occluded = false;

                for (int tri = 0; tri < totalTriangles; tri++) {
                    const Vec3 v0 = mesh.vertices[mesh.indices[tri * 3]];
                    const Vec3 v1 = mesh.vertices[mesh.indices[tri * 3 + 1]];
                    const Vec3 v2 = mesh.vertices[mesh.indices[tri * 3 + 2]];

                    // Same Moller-Trumbore test as rayTriangleIntersect on the GPU
                    float e1x = v1.x - v0.x, e1y = v1.y - v0.y, e1z = v1.z - v0.z;
                    float e2x = v2.x - v0.x, e2y = v2.y - v0.y, e2z = v2.z - v0.z;

                    // q = dir x e2
                    float qx = diry * e2z - dirz * e2y;
                    float qy = dirz * e2x - dirx * e2z;
                    float qz = dirx * e2y - diry * e2x;

                    float a = e1x * qx + e1y * qy + e1z * qz;
                    if (a < cpuEps) continue;

                    float f = 1.0f / a;
                    float sx = o.x - v0.x, sy = o.y - v0.y, sz = o.z - v0.z;
                    float u = f * (sx * qx + sy * qy + sz * qz);
                    if (u < cpuEps) continue;

                    // r = s x e1
                    float rx = sy * e1z - sz * e1y;
                    float ry = sz * e1x - sx * e1z;
                    float rz = sx * e1y - sy * e1x;

                    float v = f * (dirx * rx + diry * ry + dirz * rz);
                    if (v < cpuEps || (u + v) > 1.0f) continue;

                    float hit = f * (e2x * rx + e2y * ry + e2z * rz);
                    if (hit < cpuEps) continue;

                    // Occluded if something is hit before reaching the target
                    if (hit < distance - cpuEps) {
                        occluded = true;
                        if (earlyExit) break;
                    }
                }

                if (!occluded) visibleCount++;
            }

            double ms = (double)(SDL_GetPerformanceCounter() - startTick) * 1000.0 / perfFreq;
            cpuTotalMs += ms;

            printf("CPU target %d (triangle %d): %d / %d cameras can see it, %.5f ms\n",
                   t, targets[t], visibleCount, numCameras, ms);
        }

        printf("CPU total: %.5f ms\n--- end CPU ray trace ---\n\n", cpuTotalMs);
    }
    /***** End of CPU reference implementation *****/

    /***** Set up renderer. Code adapted from lab code used in EN 605.767 - Applied computer graphics ******/
    // Initialize SDL
    #ifdef __linux__
        setenv("SDL_VIDEODRIVER", "x11", 1);
    #endif
    if(!SDL_Init(SDL_INIT_VIDEO))
    {
        std::cout << "Error initializing SDL: " << SDL_GetError() << '\n';
        exit(1);
    }

    // Initialize display mode and window
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_CORE);
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, 1);
    SDL_GL_SetAttribute(SDL_GL_MULTISAMPLEBUFFERS, 1);
    SDL_GL_SetAttribute(SDL_GL_MULTISAMPLESAMPLES, 4);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, 24);

    SDL_PropertiesID props = SDL_CreateProperties();
    if(props == 0)
    {
        std::cout << "Error creating SDL Window Properties: " << SDL_GetError() << '\n';
        exit(1);
    }

    SDL_SetStringProperty(
        props, SDL_PROP_WINDOW_CREATE_TITLE_STRING, "Visibility Detection");
    SDL_SetBooleanProperty(props, SDL_PROP_WINDOW_CREATE_RESIZABLE_BOOLEAN, true);
    SDL_SetBooleanProperty(props, SDL_PROP_WINDOW_CREATE_OPENGL_BOOLEAN, true);
    SDL_SetNumberProperty(props, SDL_PROP_WINDOW_CREATE_WIDTH_NUMBER, 800);
    SDL_SetNumberProperty(props, SDL_PROP_WINDOW_CREATE_HEIGHT_NUMBER, 600);
    SDL_SetNumberProperty(props, SDL_PROP_WINDOW_CREATE_X_NUMBER, 100);
    SDL_SetNumberProperty(props, SDL_PROP_WINDOW_CREATE_Y_NUMBER, 100);

    SDL_Window *g_sdl_window = SDL_CreateWindowWithProperties(props);
    if(g_sdl_window == nullptr)
    {
        std::cout << "Error initializing SDL Window" << SDL_GetError() << '\n';
        exit(1);
    }

    // Initialize OpenGL
    SDL_GLContext g_gl_context = SDL_GL_CreateContext(g_sdl_window);

    std::cout << "OpenGL  " << glGetString(GL_VERSION) << ", GLSL "
            << glGetString(GL_SHADING_LANGUAGE_VERSION) << '\n';

    int32_t glew_init_result = glewInit();
    if(GLEW_OK != glew_init_result)
    {
        std::cout << "GLEW Error: " << glewGetErrorString(glew_init_result) << '\n';
        exit(EXIT_FAILURE);
    }

    // Set the clear color to black. Any part of the window outside the
    // viewport should appear black
    glClearColor(0.0f, 0.0f, 0.0f, 0.0f);

    // Enable multi-sample anti-aliasing
    glEnable(GL_MULTISAMPLE);

    // Enable depth testing
    glEnable(GL_DEPTH_TEST);

    // Enable back face polygon removal
    glFrontFace(GL_CCW);
    glCullFace(GL_BACK);
    glEnable(GL_CULL_FACE);
    /***** End of renderer setup *****/

    /***** Set up shaders, model buffers, and shared buffers ******/
    GLuint meshShader = createShaderProgram(meshVS, meshFS);
    GLuint lineShader = createShaderProgram(lineVS, lineFS);

    // Generate vertex buffers for the vertex list and the face list
    GLuint vbo_, facebuffer_, vao_;
    glGenBuffers(1, &vbo_);
    glGenBuffers(1, &facebuffer_);

    // Bind the vertex list to the vertex buffer object
    glBindBuffer(GL_ARRAY_BUFFER, vbo_);
    glBufferData(GL_ARRAY_BUFFER, mesh.vertices.size() * sizeof(Vec3), mesh.vertices.data(), GL_STATIC_DRAW);

    // Bind the face list to the vertex buffer object
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, facebuffer_);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, mesh.indices.size() * sizeof(uint32_t), mesh.indices.data(), GL_STATIC_DRAW);

    // Allocate a VAO, enable it and set the vertex attribute arrays and pointers
    glGenVertexArrays(1, &vao_);
    glBindVertexArray(vao_);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(Vec3), 0); 
    glEnableVertexAttribArray(0);

    // Bind the face list buffer and draw. Note the use of 0 offset in glDrawElements
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, facebuffer_);

    cudaGraphicsResource* vboRes;
    cudaGraphicsResource* eboRes;
    cudaGraphicsGLRegisterBuffer(&vboRes, vbo_,        cudaGraphicsRegisterFlagsReadOnly);
    cudaGraphicsGLRegisterBuffer(&eboRes, facebuffer_, cudaGraphicsRegisterFlagsReadOnly);
    cudaGraphicsMapResources(1, &vboRes, 0);
    cudaGraphicsMapResources(1, &eboRes, 0);

    Vec3*     d_verts;   size_t vBytes;
    uint32_t* d_indices; size_t iBytes;
    cudaGraphicsResourceGetMappedPointer((void**)&d_verts,   &vBytes, vboRes);
    cudaGraphicsResourceGetMappedPointer((void**)&d_indices, &iBytes, eboRes);

    std::vector<float> zeros(totalTriangles, 0.f);
    GLuint visSSBO = 0;
    cudaGraphicsResource* visRes = nullptr;
    glGenBuffers(1, &visSSBO);
    glBindBuffer(GL_SHADER_STORAGE_BUFFER, visSSBO);
    glBufferData(GL_SHADER_STORAGE_BUFFER, totalTriangles * sizeof(float), zeros.data(), GL_DYNAMIC_DRAW);
    cudaGraphicsGLRegisterBuffer(&visRes, visSSBO, cudaGraphicsRegisterFlagsNone);
    glBindBufferBase(GL_SHADER_STORAGE_BUFFER, 0, visSSBO);

    GLuint rayVAO, rayVBO; 
    cudaGraphicsResource* rayRes = nullptr;
    glGenVertexArrays(1, &rayVAO); 
    glBindVertexArray(rayVAO);
    glGenBuffers(1, &rayVBO);
    glBindBuffer(GL_ARRAY_BUFFER, rayVBO);
    glBufferData(GL_ARRAY_BUFFER, 2 * numPairs * sizeof(Vec3), nullptr, GL_DYNAMIC_DRAW);
    cudaGraphicsGLRegisterBuffer(&rayRes, rayVBO, cudaGraphicsRegisterFlagsWriteDiscard);
    glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, sizeof(Vec3), 0); 
    glEnableVertexAttribArray(0);
    /***** End of buffer setup *****/

	/***** Allocate device and host memory for later calculations *****/
    cudaStream_t* streams;
	cudaMallocHost((void**)&streams, cameras.size() * sizeof(cudaStream_t));

	float** outputs;
	cudaMallocHost((void**)&outputs, numPairs * sizeof(float*));

    int* occluded;
    cudaMallocHost(&occluded, numPairs * sizeof(int));

	Vec3** d_cameras;
	cudaMallocHost((void**)&d_cameras, cameras.size() * sizeof(Vec3*));

	float** d_outputs;
	cudaMallocHost((void**)&d_outputs, numPairs * sizeof(float*));

    char* d_occluded;
    cudaMalloc(&d_occluded, numPairs * sizeof(char));

	for (int i = 0; i < cameras.size(); i++) {
		cudaStreamCreate(&streams[i]);
		cudaMalloc((void**)&d_cameras[i], sizeof(Vec3));
	}
    for (int i = 0; i < numPairs; i++) {
        cudaMalloc((void**)&d_outputs[i], totalTriangles * sizeof(float));
        cudaMallocHost((void**)&outputs[i], totalTriangles * sizeof(float));
    }

	//Epsilon for ray-triangle intersection to account for floating point rounding errors
	float epsilon = 1.0e-5; 
	cudaMemcpyToSymbol(d_epsilon, &epsilon, sizeof(float), 0, cudaMemcpyHostToDevice);
    /**********/

    /***** Run kernel and record time *****/
	cudaEvent_t kernel_start1, kernel_stop1;

    float delta_time = 0.0f;
	cudaEventCreate(&kernel_start1);
	cudaEventCreateWithFlags(&kernel_stop1, cudaEventBlockingSync);

	cudaEventRecord(kernel_start1,0);
        
	//Run ray trace kernel concurrently using CUDA streams
	for(int i = 0; i < cameras.size(); i++) {
        cudaMemcpyAsync(d_cameras[i], &cameras[i], sizeof(Vec3), cudaMemcpyHostToDevice, streams[i]);
        for(int j = 0; j < numTargets; j++) {
            int k = i * numTargets + j;

            float distance = vecLength(vecSubtract(cameras[i], targetCenters[j]));

            rayTraceKernel<<<blocks, blockSize, 0, streams[i]>>>(totalTriangles, distance, targetTris[j], d_verts, d_indices, d_cameras[i], d_outputs[k], &d_occluded[k]);

            cudaMemcpyAsync(&occluded[k], &d_occluded[k], sizeof(char), cudaMemcpyDeviceToHost, streams[i]);
        }
    }

	cudaEventRecord(kernel_stop1,0);
	cudaEventSynchronize(kernel_stop1);
	cudaEventElapsedTime(&delta_time, kernel_start1, kernel_stop1);

	cudaDeviceSynchronize();

	printf("Stream Ray trace kernel took: %.5fms\n ", delta_time);
    /***** *****/
    
    // Clean up device memory
    cudaGraphicsUnmapResources(1, &vboRes, 0);
    cudaGraphicsUnmapResources(1, &eboRes, 0);

    /***** Read back results from device *****/ 
    std::vector<Vec3> rayVerts(2 * numPairs);
    for (int j = 0; j < numTargets; j++) {
        for (int i = 0; i < numCameras; i++) { 
            int k = j * numCameras + i;
            rayVerts[2*k] = cameras[i]; 
            rayVerts[2*k + 1] = targetCenters[j]; 
        }
    }

    cudaGraphicsMapResources(1, &rayRes, 0);
    void* dRays; size_t b;
    cudaGraphicsResourceGetMappedPointer(&dRays, &b, rayRes);
    cudaMemcpy(dRays, rayVerts.data(), rayVerts.size() * sizeof(Vec3), cudaMemcpyHostToDevice);
    cudaGraphicsUnmapResources(1, &rayRes, 0);
    
    std::vector<char> visible(numPairs, 1);
    for (int i = 0; i < numCameras; i++) {
        for (int j = 0; j < numTargets; j++) {
            visible[i*numTargets + j] = (occluded[i*numTargets + j] == 0);
        }
    }

    std::vector<std::vector<GLint>>   visFirst(numTargets);
    std::vector<std::vector<GLsizei>> visCount(numTargets);
    for (int i = 0; i < numTargets; i++) {
        for (int j = 0; j < numCameras; j++) {
            if (visible[j * numTargets + i]) {
                visFirst[i].push_back(2 * (i * numCameras + j));
                visCount[i].push_back(2);
            }
        }
    }
    /***** *****/

    /***** Render loop *****/
    int  selectedRay = 0;
    int selectedTarget = 0;
    bool rerender = true, running = true, dragging = false;

    while (running) {
        SDL_Event e;
        while (SDL_PollEvent(&e)) {
            switch (e.type) {
            case SDL_EVENT_QUIT: running = false; break;
            case SDL_EVENT_KEY_DOWN:
                if (e.key.key == SDLK_ESCAPE) running = false;
                if (e.key.key == SDLK_RIGHT) { selectedRay = (selectedRay + 1) % numCameras; rerender = true; }
                if (e.key.key == SDLK_LEFT)  { selectedRay = (selectedRay - 1 + numCameras) % numCameras; rerender = true; }
                if (e.key.key == SDLK_UP)    { selectedTarget = (selectedTarget + 1) % numTargets; rerender = true; }
                if (e.key.key == SDLK_DOWN)  { selectedTarget = (selectedTarget - 1 + numTargets) % numTargets; rerender = true; }
                break;
            case SDL_EVENT_MOUSE_BUTTON_DOWN: if (e.button.button == SDL_BUTTON_LEFT) dragging = true;  break;
            case SDL_EVENT_MOUSE_BUTTON_UP:   if (e.button.button == SDL_BUTTON_LEFT) dragging = false; break;
            case SDL_EVENT_MOUSE_MOTION:
                if (dragging) {
                    cam.yaw  -= e.motion.xrel * 0.01f;
                    cam.pitch = glm::clamp(cam.pitch + e.motion.yrel * 0.01f, -1.5f, 1.5f);
                }
                break;
            case SDL_EVENT_MOUSE_WHEEL: cam.dist *= (e.wheel.y > 0 ? 0.9f : 1.1f); break;
            }
        }

        /***** CUDA phase: copy the selected camera's results into the shared SSBO *****/
        if (rerender) {
            cudaGraphicsMapResources(1, &visRes, 0);
            void* dOcc; size_t b;
            cudaGraphicsResourceGetMappedPointer(&dOcc, &b, visRes);

            cudaMemcpy(dOcc, d_outputs[selectedRay*numTargets+selectedTarget], totalTriangles * sizeof(float), cudaMemcpyDeviceToDevice);
            cudaGraphicsUnmapResources(1, &visRes, 0);

            char title[160];
            snprintf(title, sizeof(title), "Target %d/%d (tri %d) Camera %d/%d - %s",
                    selectedTarget + 1, numTargets, targets[selectedTarget], selectedRay, numCameras - 1, visible[selectedRay * numTargets + selectedTarget] ? "VISIBLE" : "OCCLUDED");
            SDL_SetWindowTitle(g_sdl_window, title);
            rerender = false;
        }
        /***** *****/

        /***** GL phase *****/
        glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);

        glm::vec3 eye = cam.target + cam.dist * glm::vec3(cosf(cam.pitch)*sinf(cam.yaw), sinf(cam.pitch), cosf(cam.pitch)*cosf(cam.yaw));
        glm::mat4 mvp = glm::perspective(glm::radians(50.f), (float)800/(float)(600), 0.01f, 1000.f)
                    * glm::lookAt(eye, cam.target, glm::vec3(0,1,0));

        glUseProgram(meshShader);
        glUniformMatrix4fv(glGetUniformLocation(meshShader, "uMVP"), 1, GL_FALSE, glm::value_ptr(mvp));
        glUniform1i(glGetUniformLocation(meshShader, "uTargetTri"), targets[selectedTarget]);
        glBindVertexArray(vao_);
        glDrawElements(GL_TRIANGLES, (GLsizei)mesh.indices.size(), GL_UNSIGNED_INT, 0);

        glUseProgram(lineShader);
        glUniformMatrix4fv(glGetUniformLocation(lineShader, "uMVP"), 1, GL_FALSE, glm::value_ptr(mvp));
        glBindVertexArray(rayVAO);
        glDisable(GL_DEPTH_TEST);
        glEnable(GL_BLEND); 
        glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        GLint colorLoc = glGetUniformLocation(lineShader, "uColor");
        glUniform4f(colorLoc, 1.f, 0.9f, 0.2f, 0.12f);   
        if (!visFirst[selectedTarget].empty())
            glMultiDrawArrays(GL_LINES, visFirst[selectedTarget].data(),
                            visCount[selectedTarget].data(),
                            (GLsizei)visFirst[selectedTarget].size());

        // selected ray: only drawn if it is clear
        if (visible[selectedRay * numTargets + selectedTarget]) {
            glUniform4f(colorLoc, 0.2f, 1.f, 0.3f, 1.f);
        } else {
            glUniform4f(colorLoc, 1.f, 0.2f, 0.2f, 1.f);
        }
        glDrawArrays(GL_LINES, 2 * (selectedTarget * numCameras + selectedRay), 2);

        glDisable(GL_BLEND);
        glEnable(GL_DEPTH_TEST);

        SDL_GL_SwapWindow(g_sdl_window);
        /***** *****/
    }
    /***** *****/

	/***** Free device and host memory *****/
	for (int i = 0; i < cameras.size(); i++) {
		cudaStreamDestroy(streams[i]);
		cudaFree(d_cameras[i]);
	}
    for (int i = 0; i < numPairs; i++) {
        cudaFree(d_outputs[i]);
        cudaFreeHost(outputs[i]);
    }
    cudaFree(d_occluded);
    cudaFreeHost(occluded);

	cudaFreeHost(d_cameras);
	cudaFreeHost(d_outputs);
	cudaFreeHost(streams);
    cudaFreeHost(outputs);

    cudaGraphicsUnregisterResource(vboRes);
    cudaGraphicsUnregisterResource(eboRes);
    glDeleteBuffers(1, &vbo_);
    glDeleteBuffers(1, &facebuffer_);
    glDeleteVertexArrays(1, &vao_);

    cudaGraphicsUnregisterResource(visRes); 
    glDeleteBuffers(1, &visSSBO);
    
    cudaGraphicsUnregisterResource(rayRes); 
    glDeleteBuffers(1, &rayVBO);
    glDeleteBuffers(1, &rayVAO);

    glDeleteProgram(meshShader);
    glDeleteProgram(lineShader);

    SDL_GL_DestroyContext(g_gl_context);
    SDL_DestroyWindow(g_sdl_window);
    SDL_Quit();
	/**********/

    return 0;
}