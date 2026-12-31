import UIKit
import ARKit
import SceneKit

final class ExplorerARViewController: UIViewController, ARSCNViewDelegate {
  private let arView = ARSCNView(frame: .zero)
  private let status = UILabel()
  private let modelNode: SCNNode
  private let modelTitle: String
  private var placedNode: SCNNode?

  init(modelNode: SCNNode, title: String) {
    self.modelNode = modelNode
    self.modelTitle = title
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .fullScreen
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    arView.frame = view.bounds
    arView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    arView.automaticallyUpdatesLighting = true
    arView.delegate = self
    view.addSubview(arView)

    let ambient = SCNNode()
    ambient.light = SCNLight()
    ambient.light?.type = .ambient
    ambient.light?.intensity = 700
    arView.scene.rootNode.addChildNode(ambient)

    let directional = SCNNode()
    directional.light = SCNLight()
    directional.light?.type = .directional
    directional.light?.intensity = 800
    directional.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
    arView.scene.rootNode.addChildNode(directional)

    let top = UIStackView()
    top.axis = .vertical
    top.spacing = 6
    top.isLayoutMarginsRelativeArrangement = true
    top.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
    top.backgroundColor = UIColor.black.withAlphaComponent(0.6)
    top.translatesAutoresizingMaskIntoConstraints = false

    let title = UILabel()
    title.text = modelTitle
    title.textColor = .white
    title.font = .boldSystemFont(ofSize: 20)
    status.text = "Move your phone slowly to find a flat surface."
    status.textColor = .white
    status.font = .systemFont(ofSize: 14)
    status.numberOfLines = 0
    top.addArrangedSubview(title)
    top.addArrangedSubview(status)
    view.addSubview(top)

    let reset = UIButton(type: .system)
    reset.setTitle("Reset", for: .normal)
    reset.tintColor = .white
    reset.addTarget(self, action: #selector(resetModel), for: .touchUpInside)

    let close = UIButton(type: .system)
    close.setTitle("Close", for: .normal)
    close.tintColor = .white
    close.addTarget(self, action: #selector(closeAR), for: .touchUpInside)

    let bottom = UIStackView(arrangedSubviews: [reset, close])
    bottom.axis = .horizontal
    bottom.distribution = .fillEqually
    bottom.backgroundColor = UIColor.black.withAlphaComponent(0.6)
    bottom.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(bottom)

    NSLayoutConstraint.activate([
      top.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      top.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      top.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      bottom.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      bottom.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      bottom.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      bottom.heightAnchor.constraint(equalToConstant: 56),
    ])

    arView.addGestureRecognizer(
      UITapGestureRecognizer(target: self, action: #selector(place(_:)))
    )
    arView.addGestureRecognizer(
      UIPanGestureRecognizer(target: self, action: #selector(rotate(_:)))
    )
    arView.addGestureRecognizer(
      UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
    )
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    let configuration = ARWorldTrackingConfiguration()
    configuration.planeDetection = [.horizontal, .vertical]
    arView.session.run(configuration)
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    arView.session.pause()
  }

  func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
    guard anchor is ARPlaneAnchor else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.placedNode == nil else { return }
      self.status.text = "Tap a surface to place the model."
    }
  }

  func session(_ session: ARSession, didFailWithError error: Error) {
    DispatchQueue.main.async { [weak self] in
      self?.status.text = "Augmented reality stopped. \(error.localizedDescription)"
    }
  }

  @objc private func place(_ gesture: UITapGestureRecognizer) {
    let point = gesture.location(in: arView)
    guard let query = arView.raycastQuery(
      from: point,
      allowing: .estimatedPlane,
      alignment: .any
    ), let hit = arView.session.raycast(query).first else {
      return
    }
    placedNode?.removeFromParentNode()
    let container = SCNNode()
    container.simdTransform = hit.worldTransform
    container.addChildNode(modelNode)
    arView.scene.rootNode.addChildNode(container)
    placedNode = container
    status.text = "Drag to rotate. Pinch to resize. Tap another surface to move."
  }

  @objc private func rotate(_ gesture: UIPanGestureRecognizer) {
    let translation = gesture.translation(in: arView)
    modelNode.eulerAngles.y += Float(translation.x) * 0.01
    gesture.setTranslation(.zero, in: arView)
  }

  @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
    let current = modelNode.scale.x
    let next = min(3, max(0.3, current * Float(gesture.scale)))
    modelNode.scale = SCNVector3(next, next, next)
    gesture.scale = 1
  }

  @objc private func resetModel() {
    placedNode?.removeFromParentNode()
    placedNode = nil
    modelNode.removeFromParentNode()
    modelNode.eulerAngles = SCNVector3Zero
    modelNode.scale = SCNVector3(1, 1, 1)
    status.text = "Tap a surface to place the model."
  }

  @objc private func closeAR() {
    dismiss(animated: true)
  }
}

enum ExplorerGLB {
  static func load(url: URL, hidden: Set<String>) throws -> SCNNode {
    let data = try Data(contentsOf: url)
    func fail() -> NSError {
      NSError(domain: "ExplorerGLB", code: 1, userInfo: [
        NSLocalizedDescriptionKey: "Unable to load this 3D model."
      ])
    }
    func uint32(_ offset: Int) throws -> Int {
      guard offset >= 0, offset + 4 <= data.count else { throw fail() }
      return Int(data[offset]) |
        (Int(data[offset + 1]) << 8) |
        (Int(data[offset + 2]) << 16) |
        (Int(data[offset + 3]) << 24)
    }
    guard try uint32(0) == 0x46546C67 else { throw fail() }
    let jsonLength = try uint32(12)
    guard 20 + jsonLength <= data.count,
          let doc = try JSONSerialization.jsonObject(
            with: data.subdata(in: 20..<(20 + jsonLength))
          ) as? [String: Any],
          let accessors = doc["accessors"] as? [[String: Any]],
          let views = doc["bufferViews"] as? [[String: Any]],
          let meshes = doc["meshes"] as? [[String: Any]],
          let nodes = doc["nodes"] as? [[String: Any]] else {
      throw fail()
    }
    let materials = doc["materials"] as? [[String: Any]] ?? []
    let binary = 28 + jsonLength

    func read(_ index: Int) throws -> [Double] {
      guard accessors.indices.contains(index) else { throw fail() }
      let a = accessors[index]
      guard let viewIndex = a["bufferView"] as? Int,
            views.indices.contains(viewIndex),
            let count = a["count"] as? Int,
            let type = a["componentType"] as? Int else { throw fail() }
      let v = views[viewIndex]
      let components: Int
      switch a["type"] as? String {
      case "SCALAR": components = 1
      case "VEC2": components = 2
      case "VEC3": components = 3
      case "VEC4": components = 4
      default: throw fail()
      }
      let size = type == 5121 ? 1 : (type == 5123 ? 2 : 4)
      let start = binary + (v["byteOffset"] as? Int ?? 0) + (a["byteOffset"] as? Int ?? 0)
      let stride = v["byteStride"] as? Int ?? components * size
      var result = [Double]()
      result.reserveCapacity(count * components)
      for i in 0..<count {
        for j in 0..<components {
          let p = start + i * stride + j * size
          guard p >= 0, p + size <= data.count else { throw fail() }
          switch type {
          case 5121:
            result.append(Double(data[p]))
          case 5123:
            result.append(Double(Int(data[p]) | (Int(data[p + 1]) << 8)))
          case 5125:
            result.append(Double(try uint32(p)))
          case 5126:
            result.append(Double(Float(bitPattern: UInt32(try uint32(p)))))
          default:
            throw fail()
          }
        }
      }
      return result
    }

    func srgb(_ value: Double) -> Float {
      let c = value <= 0.0031308
        ? value * 12.92
        : 1.055 * pow(value, 1 / 2.4) - 0.055
      return Float(c)
    }

    var positions = [SCNVector3]()
    var colors = [Float]()
    var lo = [Float](repeating: .greatestFiniteMagnitude, count: 3)
    var hi = [Float](repeating: -.greatestFiniteMagnitude, count: 3)

    for node in nodes {
      guard let meshIndex = node["mesh"] as? Int,
            meshes.indices.contains(meshIndex),
            let primitives = meshes[meshIndex]["primitives"] as? [[String: Any]] else {
        continue
      }
      let extras = node["extras"] as? [String: Any]
      let part = extras?["part"] as? String ?? node["name"] as? String ?? "main"
      for primitive in primitives {
        guard let attributes = primitive["attributes"] as? [String: Int],
              let positionIndex = attributes["POSITION"] else { throw fail() }
        let values = try read(positionIndex)
        let indices: [Int]
        if let index = primitive["indices"] as? Int {
          indices = try read(index).map { Int($0) }
        } else {
          indices = Array(0..<(values.count / 3))
        }
        var color: [Double] = [0.7, 0.7, 0.7, 1]
        if let m = primitive["material"] as? Int, materials.indices.contains(m),
           let pbr = materials[m]["pbrMetallicRoughness"] as? [String: Any],
           let base = pbr["baseColorFactor"] as? [Double] {
          color = base
        }
        var i = 0
        while i + 2 < indices.count {
          var triangle = [SCNVector3]()
          for k in 0..<3 {
            let at = indices[i + k] * 3
            guard at >= 0, at + 2 < values.count else { throw fail() }
            let v = SCNVector3(
              Float(values[at]),
              Float(values[at + 1]),
              Float(values[at + 2])
            )
            lo[0] = min(lo[0], v.x)
            lo[1] = min(lo[1], v.y)
            lo[2] = min(lo[2], v.z)
            hi[0] = max(hi[0], v.x)
            hi[1] = max(hi[1], v.y)
            hi[2] = max(hi[2], v.z)
            triangle.append(v)
          }
          if !hidden.contains(part) {
            positions.append(contentsOf: triangle)
            for _ in 0..<3 {
              colors.append(contentsOf: [
                srgb(color[0]), srgb(color[1]), srgb(color[2]), 1
              ])
            }
          }
          i += 3
        }
      }
    }
    guard !positions.isEmpty else { throw fail() }

    let extent = max(hi[0] - lo[0], max(hi[1] - lo[1], hi[2] - lo[2]))
    let scale: Float = extent > 0 ? 0.5 / extent : 1
    let center = (0..<3).map { (lo[$0] + hi[$0]) / 2 }
    var normals = [SCNVector3]()
    normals.reserveCapacity(positions.count)
    for i in stride(from: 0, to: positions.count, by: 3) {
      for k in 0..<3 {
        let p = positions[i + k]
        positions[i + k] = SCNVector3(
          (p.x - center[0]) * scale,
          (p.y - lo[1]) * scale,
          (p.z - center[2]) * scale
        )
      }
      let a = positions[i], b = positions[i + 1], c = positions[i + 2]
      let u = SIMD3<Float>(b.x - a.x, b.y - a.y, b.z - a.z)
      let v = SIMD3<Float>(c.x - a.x, c.y - a.y, c.z - a.z)
      let cross = simd_cross(u, v)
      let length = simd_length(cross)
      let n = length > 0 ? cross / length : SIMD3<Float>(0, 1, 0)
      for _ in 0..<3 {
        normals.append(SCNVector3(n.x, n.y, n.z))
      }
    }

    let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
    let colorSource = SCNGeometrySource(
      data: colorData,
      semantic: .color,
      vectorCount: positions.count,
      usesFloatComponents: true,
      componentsPerVector: 4,
      bytesPerComponent: 4,
      dataOffset: 0,
      dataStride: 16
    )
    let indices = (0..<positions.count).map { UInt32($0) }
    let indexData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
    let element = SCNGeometryElement(
      data: indexData,
      primitiveType: .triangles,
      primitiveCount: positions.count / 3,
      bytesPerIndex: 4
    )
    let geometry = SCNGeometry(
      sources: [
        SCNGeometrySource(vertices: positions),
        SCNGeometrySource(normals: normals),
        colorSource,
      ],
      elements: [element]
    )
    let material = SCNMaterial()
    material.diffuse.contents = UIColor.white
    material.lightingModel = .lambert
    material.isDoubleSided = true
    geometry.materials = [material]
    return SCNNode(geometry: geometry)
  }
}
