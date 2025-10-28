# Secreto para las credenciales de MySQL y usuarios de la app
resource "aws_secretsmanager_secret" "app_secrets" {
  name        = "conciliacion-coosalud-secrets"
  description = "Credenciales de base de datos y usuarios para la aplicación de conciliación"

  tags = {
    Name = "conciliacion-coosalud-secrets"
  }
}

resource "aws_secretsmanager_secret_version" "app_secrets" {
  secret_id = aws_secretsmanager_secret.app_secrets.id
  secret_string = jsonencode({
    MYSQL_HOST     = "utamsys-db-dev.cdacuq2kuzcp.us-east-1.rds.amazonaws.com"
    MYSQL_PORT     = "3306"
    MYSQL_DB       = "coosalud_febrero"
    MYSQL_USER     = "dbadmin"
    MYSQL_PASSWORD = "##ZFTK-Z1dZ3aDwP"
    APP_USERS      = "maritzabenitezangel@gmail.com:Maritza842,jorgecc1989@hotmail.com:Jorge480,mpaulad2829@gmail.com:Maria175,patoe3249@gmail.com:Olga691,moni.gomez0528@gmail.com:Monica523,jfgomezprada@gmail.com:Jose314,ingrithjara.1245@gmail.com:Ingrith907,solanlly.lopeza@gmail.com:Solanlly268,mafemero0105@gmail.com:Mafe731,dani.robayo07@gmail.com:Daniel459,Angiesuarezm90@gmail.com:Angie642,juansebastv84@gmail.com:JuanSeb583,samupedreros2014@gmail.com:Sandra936,superadmin@admin.com:SuperAdmin999,alejandra_parra3009@hotmail.com:Jenny418,molinaandres1522@gmail.com:Victor205,Juanesnc16@gmail.com:Prueba764,admin@hoc.com.co:AdminHoc871,fernando@designingsolutions.com.co:Fernando123,german@designingsolutions.com.co:German123,andres@designingsolutions.com.co:Andres123"
  })
}

# Permisos para que ECS pueda leer los secretos
data "aws_iam_policy_document" "secrets_policy" {
  statement {
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue"
    ]
    resources = [aws_secretsmanager_secret.app_secrets.arn]
  }
}

resource "aws_iam_role_policy" "secrets_policy" {
  name   = "ECSSecretsPolicy"
  role   = aws_iam_role.task_execution_role.id
  policy = data.aws_iam_policy_document.secrets_policy.json
}
